// Test-only Wayland input and session lock client. Used on an isolated niri.
#include <linux/input-event-codes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wayland-client.h>

#include "ext-session-lock-v1-client-protocol.h"
#include "wlr-virtual-pointer-unstable-v1-client-protocol.h"

static struct zwlr_virtual_pointer_manager_v1* pointer_manager;
static struct ext_session_lock_manager_v1* lock_manager;
static int locked;

static void global(void* data, struct wl_registry* registry, uint32_t name,
                   const char* interface, uint32_t version) {
  (void)data;
  (void)version;
  if (!strcmp(interface, "zwlr_virtual_pointer_manager_v1"))
    pointer_manager = wl_registry_bind(
        registry, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
  if (!strcmp(interface, "ext_session_lock_manager_v1"))
    lock_manager = wl_registry_bind(
        registry, name, &ext_session_lock_manager_v1_interface, 1);
}

static void global_remove(void* data, struct wl_registry* registry,
                          uint32_t name) {
  (void)data;
  (void)registry;
  (void)name;
}

static void lock_ready(void* data, struct ext_session_lock_v1* lock) {
  (void)data;
  (void)lock;
  locked = 1;
}

static void lock_finished(void* data, struct ext_session_lock_v1* lock) {
  (void)data;
  (void)lock;
  fputs("Compositor refused test lock\n", stderr);
  exit(1);
}

int main(int argc, char** argv) {
  if (argc < 2) return 2;
  struct wl_display* display = wl_display_connect(NULL);
  if (!display) return 3;
  struct wl_registry* registry = wl_display_get_registry(display);
  const struct wl_registry_listener globals = {global, global_remove};
  wl_registry_add_listener(registry, &globals, NULL);
  if (wl_display_roundtrip(display) < 0) return 4;
  if (!strcmp(argv[1], "click") && argc == 4 && pointer_manager) {
    struct zwlr_virtual_pointer_v1* pointer =
        zwlr_virtual_pointer_manager_v1_create_virtual_pointer(pointer_manager,
                                                               NULL);
    zwlr_virtual_pointer_v1_motion_absolute(
        pointer, 1, atoi(argv[2]), atoi(argv[3]), 10000, 10000);
    zwlr_virtual_pointer_v1_frame(pointer);
    zwlr_virtual_pointer_v1_button(pointer, 2, BTN_LEFT,
                                  WL_POINTER_BUTTON_STATE_PRESSED);
    zwlr_virtual_pointer_v1_frame(pointer);
    zwlr_virtual_pointer_v1_button(pointer, 3, BTN_LEFT,
                                  WL_POINTER_BUTTON_STATE_RELEASED);
    zwlr_virtual_pointer_v1_frame(pointer);
    wl_display_roundtrip(display);
    zwlr_virtual_pointer_v1_destroy(pointer);
  } else if (!strcmp(argv[1], "lock") && lock_manager) {
    struct ext_session_lock_v1* lock =
        ext_session_lock_manager_v1_lock(lock_manager);
    const struct ext_session_lock_v1_listener listener = {
        lock_ready, lock_finished};
    ext_session_lock_v1_add_listener(lock, &listener, NULL);
    while (!locked)
      if (wl_display_dispatch(display) < 0) return 5;
    // The compositor's opaque fallback covers the isolated test output.
    // No user's desktop is ever locked by the verification driver.
    puts("locked");
    fflush(stdout);
    if (getchar() == EOF) return 6;
    ext_session_lock_v1_unlock_and_destroy(lock);
    wl_display_roundtrip(display);
  } else {
    return 7;
  }
  wl_display_disconnect(display);
  return 0;
}
