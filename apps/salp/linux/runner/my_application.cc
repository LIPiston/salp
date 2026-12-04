#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"
#include "wayland_window.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* window;
  FlMethodChannel* lock_channel;
  FlMethodChannel* duplicate_launch_channel;
  GDBusConnection* lock_bus;
  guint lock_subscription;
  guint gnome_lock_subscription;
  gboolean duplicate_launch_pending;
  gboolean start_hidden;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static void first_frame_cb(MyApplication* self, FlView* view) {
  // The Wayland startup path maps the GTK parent so Flutter can render; hide
  // it again before presenting the first actual frame for a silent autostart.
  auto* toplevel = gtk_widget_get_toplevel(GTK_WIDGET(view));
  if (self->start_hidden) {
    gtk_widget_hide(toplevel);
  } else {
    gtk_widget_show(toplevel);
  }
}

// ScreenSaver ActiveChanged is emitted by GNOME/KDE/freedesktop lockers.
// Sender is matched through its well-known bus name; arbitrary peers cannot
// impersonate it via a signal path alone.
static void screensaver_changed(GDBusConnection*, const gchar*, const gchar*,
                                const gchar*, const gchar*, GVariant* parameters,
                                gpointer user_data) {
  auto* self = MY_APPLICATION(user_data);
  gboolean active = FALSE;
  if (g_variant_is_of_type(parameters, G_VARIANT_TYPE("(b)"))) {
    g_variant_get(parameters, "(b)", &active);
    if (self->lock_channel) {
      fl_method_channel_invoke_method(self->lock_channel, active ? "lock" : "unlock", nullptr,
                                      nullptr, nullptr, nullptr);
    }
  }
}

static void notify_duplicate_launch(MyApplication* self) {
  if (self->duplicate_launch_channel == nullptr) {
    self->duplicate_launch_pending = TRUE;
    return;
  }
  fl_method_channel_invoke_method(self->duplicate_launch_channel,
                                  "duplicateLaunch", nullptr, nullptr, nullptr,
                                  nullptr);
}

static void create_view(GtkWindow* window) {
  auto* self = MY_APPLICATION(gtk_window_get_application(window));
  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  salp_window_set_child(window, GTK_WIDGET(view));

  // On Wayland salp_window_start has already presented the GTK parent.
  // Other backends retain Flutter's first-frame startup behavior.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  g_autoptr(FlStandardMethodCodec) lock_codec = fl_standard_method_codec_new();
  self->lock_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "dev.salp/session-lock", FL_METHOD_CODEC(lock_codec));
  g_autoptr(FlStandardMethodCodec) duplicate_codec =
      fl_standard_method_codec_new();
  self->duplicate_launch_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "dev.salp/duplicate-launch", FL_METHOD_CODEC(duplicate_codec));
  if (self->duplicate_launch_pending) {
    self->duplicate_launch_pending = FALSE;
    notify_duplicate_launch(self);
  }
  self->lock_bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (self->lock_bus) {
    self->lock_subscription = g_dbus_connection_signal_subscribe(
        self->lock_bus, "org.freedesktop.ScreenSaver", "org.freedesktop.ScreenSaver",
        "ActiveChanged", nullptr, nullptr, G_DBUS_SIGNAL_FLAGS_NONE,
        screensaver_changed, self, nullptr);
    // Some GNOME sessions expose only their namespaced service.
    self->gnome_lock_subscription = g_dbus_connection_signal_subscribe(
        self->lock_bus, "org.gnome.ScreenSaver", "org.gnome.ScreenSaver",
        "ActiveChanged", nullptr, nullptr, G_DBUS_SIGNAL_FLAGS_NONE,
        screensaver_changed, self, nullptr);
  }

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

static void my_application_window_destroyed(GtkWidget*, gpointer user_data) {
  auto* self = MY_APPLICATION(user_data);
  self->window = nullptr;
  self->duplicate_launch_pending = FALSE;
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window != nullptr) {
    // A repeated launch becomes a D-Bus activation on the primary instance.
    // Do not create a second window or engine; let Dart decide whether the
    // hidden window should be shown, focused or left in the tray.
    notify_duplicate_launch(self);
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);
  gtk_window_set_title(window, "salp");
  self->window = window;
  g_signal_connect(window, "destroy",
                   G_CALLBACK(my_application_window_destroyed), self);

  salp_window_start(window, create_view);
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  gboolean has_startup = FALSE;
  gboolean has_silent = FALSE;
  for (gchar** arg = self->dart_entrypoint_arguments; arg && *arg; ++arg) {
    if (g_strcmp0(*arg, "--startup") == 0) has_startup = TRUE;
    if (g_strcmp0(*arg, "--silent") == 0) has_silent = TRUE;
  }
  // Only an autostart entry hides the initial window. A normal manual launch
  // stays visible even when silent startup is saved in the vault.
  self->start_hidden = has_startup && has_silent;

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  if (self->lock_bus && self->lock_subscription) {
    g_dbus_connection_signal_unsubscribe(self->lock_bus, self->lock_subscription);
  }
  if (self->lock_bus && self->gnome_lock_subscription) {
    g_dbus_connection_signal_unsubscribe(self->lock_bus, self->gnome_lock_subscription);
  }
  g_clear_object(&self->lock_channel);
  g_clear_object(&self->duplicate_launch_channel);
  g_clear_object(&self->lock_bus);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

#if GLIB_CHECK_VERSION(2, 74, 0)
#define SALP_APPLICATION_DEFAULT_FLAGS G_APPLICATION_DEFAULT_FLAGS
#else
#define SALP_APPLICATION_DEFAULT_FLAGS G_APPLICATION_FLAGS_NONE
#endif

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     SALP_APPLICATION_DEFAULT_FLAGS, nullptr));
}
