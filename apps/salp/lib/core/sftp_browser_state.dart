import 'dart:typed_data';

enum SftpSort { name, size, modified }

/// Which of the two file panes is the keyboard/action target. The local pane
/// only exists on desktop platforms.
enum SftpPane { local, remote }

/// Ephemeral browsing preferences belong to one session, not to its mounted
/// page. They are never serialized to the repository or shared between hosts.
class SftpBrowserState {
  String query = '';
  bool showHidden = true;
  SftpSort sort = SftpSort.name;
  bool ascending = true;
  final selected = <String>{};
  Uint8List? selectionPath;
  String? focused;
  double scrollOffset = 0;
  bool queueCollapsed = false;
  SftpPane pane = SftpPane.remote;
  int revision = 0;

  void clear() {
    query = '';
    showHidden = true;
    sort = SftpSort.name;
    ascending = true;
    selected.clear();
    selectionPath = null;
    focused = null;
    scrollOffset = 0;
    queueCollapsed = false;
    revision++;
  }
}
