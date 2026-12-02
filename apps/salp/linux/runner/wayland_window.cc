#include "wayland_window.h"

#include <gdk/gdkwayland.h>
#include <wayland-client.h>

struct SalpWaylandHost {
  GtkBox parent_instance;
};
struct SalpWaylandHostClass {
  GtkBoxClass parent_class;
};
G_DEFINE_TYPE(SalpWaylandHost, salp_wayland_host, GTK_TYPE_BOX)

static void salp_wayland_host_size_allocate(GtkWidget* widget,
                                             GtkAllocation* allocation) {
  auto* top = gtk_widget_get_toplevel(widget);
  auto* window = gtk_widget_get_window(top);
  if (window && GDK_IS_WAYLAND_WINDOW(window) && gtk_widget_get_mapped(top)) {
    // Flush the synchronized child's previous buffer before Flutter waits for
    // a resized frame. Otherwise EGL can wait for buffer release while holding
    // the mutex that GTK's size allocation needs, preventing GTK's next commit.
    auto* surface = gdk_wayland_window_get_wl_surface(window);
    if (surface) wl_surface_commit(surface);
  }
  GTK_WIDGET_CLASS(salp_wayland_host_parent_class)
      ->size_allocate(widget, allocation);
}

static void salp_wayland_host_class_init(SalpWaylandHostClass* klass) {
  GTK_WIDGET_CLASS(klass)->size_allocate = salp_wayland_host_size_allocate;
}

static void salp_wayland_host_init(SalpWaylandHost*) {}

namespace {

struct WindowState {
  GtkWindow* window;
  void (*create_view)(GtkWindow*);
  wl_callback* frame = nullptr;
  guint scale_idle = 0;
  guint map_idle = 0;
  gint scale = 1;
  bool started = false;
};

void destroy_state(gpointer data) {
  auto* state = static_cast<WindowState*>(data);
  g_signal_handlers_disconnect_by_data(state->window, state);
  if (state->frame) wl_callback_destroy(state->frame);
  if (state->scale_idle) g_source_remove(state->scale_idle);
  if (state->map_idle) g_source_remove(state->map_idle);
  delete state;
}

void frame_done(void* data, wl_callback* callback, uint32_t) {
  auto* state = static_cast<WindowState*>(data);
  wl_callback_destroy(callback);
  state->frame = nullptr;
  state->scale = gtk_widget_get_scale_factor(GTK_WIDGET(state->window));
  state->started = true;
  state->create_view(state->window);
}

const wl_callback_listener frame_listener = {frame_done};

gboolean refresh_scale(gpointer data) {
  auto* state = static_cast<WindowState*>(data);
  state->scale_idle = 0;
  const gint scale = gtk_widget_get_scale_factor(GTK_WIDGET(state->window));
  if (scale == state->scale) return G_SOURCE_REMOVE;
  state->scale = scale;
  if (!state->started ||
      !gtk_widget_get_visible(GTK_WIDGET(state->window))) {
    return G_SOURCE_REMOVE;
  }

  // Flutter 3.50's subsurface renderer sets wl_surface.buffer_scale only when
  // creating its EGL surface. GTK updates Flutter's metrics when the integer
  // scale changes, but the old surface keeps its old scale. Remapping through
  // GTK makes Flutter rebind that surface without restarting the Dart engine,
  // replacing the widget tree, or touching private Flutter object layouts.
  // The compositor may assign a new window ID/placement during this operation.
  gtk_widget_hide(GTK_WIDGET(state->window));
  gtk_widget_show(GTK_WIDGET(state->window));
  return G_SOURCE_REMOVE;
}

void scale_changed(GObject*, GParamSpec*, gpointer data) {
  auto* state = static_cast<WindowState*>(data);
  if (!state->scale_idle) {
    state->scale_idle = g_idle_add(refresh_scale, state);
  }
}

void window_destroyed(GtkWidget* window, gpointer) {
  // GtkWidget::destroy can precede GObject disposal by an arbitrary interval.
  // Cancel Wayland callbacks and GLib sources now, not at finalization.
  g_object_set_data(G_OBJECT(window), "salp-wayland-window", nullptr);
}

// Flutter 3.50's Wayland subsurface renderer can leave a remapped window black:
// the surface is not redrawn because GTK performs no size allocation on remap.
// Queueing a resize on the view's leaf widgets from the toplevel's "map-event"
// makes size_allocate run and the window redraws.
// https://github.com/flutter/flutter/issues/197519
void queue_resize_leaves(GtkWidget* widget, gpointer) {
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), queue_resize_leaves, nullptr);
  } else {
    gtk_widget_queue_resize(widget);
  }
}

gboolean queue_remap_resize(gpointer data) {
  auto* state = static_cast<WindowState*>(data);
  state->map_idle = 0;
  // The first map only presents the GTK parent; the engine view is created
  // later by the compositor frame callback.
  if (!state->started) return G_SOURCE_REMOVE;
  auto* host = gtk_bin_get_child(GTK_BIN(state->window));
  if (host == nullptr) return G_SOURCE_REMOVE;
  GList* children = gtk_container_get_children(GTK_CONTAINER(host));
  auto* view = children == nullptr ? nullptr : GTK_WIDGET(children->data);
  if (view != nullptr) queue_resize_leaves(view, nullptr);
  g_list_free(children);
  return G_SOURCE_REMOVE;
}

gboolean window_mapped(GtkWidget*, GdkEvent*, gpointer data) {
  auto* state = static_cast<WindowState*>(data);
  if (!state->map_idle) {
    state->map_idle = g_idle_add(queue_remap_resize, state);
  }
  return FALSE;
}

}  // namespace

void salp_window_set_child(GtkWindow* window, GtkWidget* child) {
  if (!GDK_IS_WAYLAND_DISPLAY(gtk_widget_get_display(GTK_WIDGET(window)))) {
    gtk_container_add(GTK_CONTAINER(window), child);
    return;
  }
  auto* host = GTK_WIDGET(g_object_new(salp_wayland_host_get_type(), nullptr));
  gtk_box_pack_start(GTK_BOX(host), child, TRUE, TRUE, 0);
  gtk_widget_show(host);
  gtk_container_add(GTK_CONTAINER(window), host);
}

void salp_window_start(GtkWindow* window,
                       void (*create_view)(GtkWindow*)) {
  auto* widget = GTK_WIDGET(window);
  if (!GDK_IS_WAYLAND_DISPLAY(gtk_widget_get_display(widget))) {
    create_view(window);
    return;
  }

  gtk_widget_realize(widget);
  auto* state = new WindowState{window, create_view};
  state->scale = gtk_widget_get_scale_factor(widget);
  g_object_set_data_full(G_OBJECT(window), "salp-wayland-window", state,
                        destroy_state);
  g_signal_connect(window, "destroy", G_CALLBACK(window_destroyed), nullptr);
  g_signal_connect(window, "map-event", G_CALLBACK(window_mapped), state);
  g_signal_connect(window, "notify::scale-factor", G_CALLBACK(scale_changed),
                   state);

  // "first-frame" from Flutter is too late: its synchronized subsurface needs
  // the GTK parent to commit a buffer before the compositor can release frames.
  // Wait for an actual compositor frame callback on the initial GTK buffer.
  // This also defers the engine when a compositor withholds callbacks while
  // locked or offscreen; after-paint only proves that GTK submitted a frame.
  auto* surface =
      gdk_wayland_window_get_wl_surface(gtk_widget_get_window(widget));
  state->frame = wl_surface_frame(surface);
  wl_callback_add_listener(state->frame, &frame_listener, state);
  gtk_widget_show(widget);
}
