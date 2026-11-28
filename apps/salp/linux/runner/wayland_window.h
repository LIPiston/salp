#ifndef RUNNER_WAYLAND_WINDOW_H_
#define RUNNER_WAYLAND_WINDOW_H_

#include <gtk/gtk.h>

// Maps a Wayland parent before starting Flutter's subsurface renderer. On other
// backends the callback runs immediately. The callback is cancelled on destroy.
void salp_window_start(GtkWindow* window, void (*create_view)(GtkWindow*));

void salp_window_set_child(GtkWindow* window, GtkWidget* child);

#endif  // RUNNER_WAYLAND_WINDOW_H_
