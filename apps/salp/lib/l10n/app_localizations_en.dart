// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get codeEditor => 'Code editor';

  @override
  String get codeFind => 'Find';

  @override
  String get codeReplace => 'Replace with';

  @override
  String get codeAll => 'Replace all';

  @override
  String get codeIndent => 'Indent';

  @override
  String get codeUndo => 'Undo';

  @override
  String get codeRedo => 'Redo';

  @override
  String get codeNext => 'Next match';

  @override
  String get appName => 'salp';

  @override
  String get filesAssociations => 'File associations';

  @override
  String get filesAssociationsNote =>
      'Choose a local application for each file extension. Double-click or Open uses the association; unmatched files keep the text preview. Remote files are downloaded to the local folder first. Changes in another application are not uploaded automatically. These settings stay on this device.';

  @override
  String get filesAssociationsEmpty =>
      'No associations yet. Add one to open files in your preferred application.';

  @override
  String get filesAssociationAdd => 'Application association';

  @override
  String get filesAssociationExtension => 'File extension';

  @override
  String get filesAssociationApplication => 'Application executable';

  @override
  String get filesAssociationChoose => 'Choose application executable';

  @override
  String get filesAssociationArguments => 'Arguments · one per line';

  @override
  String filesAssociationArgumentsHint(String file) {
    return 'Use $file on its own line for the file path, or leave it out to append the path. Spaces are preserved; do not add shell quotes. Compound extensions such as .tar.gz are supported.';
  }

  @override
  String get filesAssociationInvalid =>
      'Enter an extension such as .txt and an application executable. Use at most 64 arguments.';

  @override
  String get filesAssociationSaveFailed =>
      'Could not save the association. Your input and previous settings are kept; try again.';

  @override
  String get filesAssociationOpenFailed =>
      'Could not open the application. Check its path and arguments in File associations. The local file is kept; you can retry or use Text preview.';

  @override
  String get filesAssociationOpened => 'Sent to the associated application';

  @override
  String get filesAssociationDownloading =>
      'Downloading to the local folder before opening…';

  @override
  String get filesTextPreview => 'Text preview';

  @override
  String get appRetry => 'Retry';

  @override
  String get appOpeningVaultError =>
      'Unable to open system secure storage or the local vault. Unlock the system keychain and try again; existing data is kept.';

  @override
  String appTemporaryFilesPending(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count temporary files could not be cleaned up; reopen the app after restoring access to the target folder.',
      one: '1 temporary file could not be cleaned up; reopen the app after restoring access to the target folder.',
      zero: 'No temporary files need cleanup.',
    );
    return '$_temp0';
  }

  @override
  String get auxCommonBack => 'Back';

  @override
  String get auxCommonCancel => 'Cancel';

  @override
  String get auxCommonClose => 'Close';

  @override
  String get auxCommonConfirm => 'OK';

  @override
  String get auxBackgroundTitle => 'Custom background';

  @override
  String get auxBackgroundDescription =>
      'Images are stored on this device. Remote images are downloaded only when you apply them.';

  @override
  String get auxBackgroundChooseImage => 'Choose local image';

  @override
  String get auxBackgroundRemove => 'Remove background';

  @override
  String get auxBackgroundUrlLabel => 'Remote image URL';

  @override
  String get auxBackgroundUrlHint => 'https://…/image.png';

  @override
  String get auxBackgroundApplyUrl => 'Apply remote image';

  @override
  String get auxBackgroundLoading => 'Reading and validating the image…';

  @override
  String get auxBackgroundUpdateFailed =>
      'The background was not updated; the previous image was kept.';

  @override
  String get auxBackgroundPreview => 'Background preview · Terminal 0123456789';

  @override
  String auxBackgroundOpacity(int percent) {
    return 'Opacity $percent%';
  }

  @override
  String auxBackgroundBlur(int px) {
    return 'Blur $px px';
  }

  @override
  String get auxBackgroundScopeLabel => 'Apply to';

  @override
  String get auxBackgroundScopeWorkspace => 'Workspace';

  @override
  String get auxBackgroundScopeTerminal => 'Terminal';

  @override
  String get auxBackgroundScopeBoth => 'Workspace and terminal';

  @override
  String get auxBackgroundFitLabel => 'Display mode';

  @override
  String get auxBackgroundFitCover => 'Fill';

  @override
  String get auxBackgroundFitContain => 'Fit';

  @override
  String get auxBackgroundFitTile => 'Tile';

  @override
  String get auxFontTitleTerminal => 'Choose terminal font';

  @override
  String get auxFontTitleUi => 'Choose interface font';

  @override
  String get auxFontSearchLabel => 'Search system fonts';

  @override
  String get auxFontShowAll => 'Show all fonts';

  @override
  String get auxFontShowAllHint =>
      'Only confirmed monospace fonts are listed by default';

  @override
  String get auxFontLoading => 'Loading fonts…';

  @override
  String get auxFontReadFailed => 'Could not read system fonts. Try again.';

  @override
  String get auxFontLoadFailed =>
      'The font could not be loaded; the previous choice was kept.';

  @override
  String get auxFontSystemDefault => 'System default';

  @override
  String get auxFontReading => 'Reading system fonts…';

  @override
  String auxFontCurrentUnavailable(String family) {
    return '$family · currently unavailable';
  }

  @override
  String get auxFontFallback => 'Falls back to a system font';

  @override
  String get auxFontMonospaceHint => 'Monospace · Aa 中文 0123456789';

  @override
  String get auxFontProportionalHint => 'Aa 中文 0123456789';

  @override
  String get auxFontRefresh => 'Refresh list';

  @override
  String get auxHighlightTitleGlobal => 'Terminal rule highlighting';

  @override
  String get auxHighlightTitleHost => 'Highlighting rules for this host';

  @override
  String get auxHighlightInherit => 'Inherit global rules';

  @override
  String get auxHighlightInheritHint =>
      'The preview uses the global rules; turn off inheritance to save host-specific rules.';

  @override
  String get auxHighlightEnable => 'Enable rule highlighting';

  @override
  String get auxHighlightEnableHint =>
      'Keeps explicit ANSI colors from programs and only changes the display';

  @override
  String get auxHighlightOrderInfo =>
      'Rules match in list order and the first match wins. Regular expressions run in a separate task; a timeout only disables highlighting for the current session.';

  @override
  String get auxHighlightRuleLimit => 'At most 64 rules';

  @override
  String get auxHighlightInvalid => 'Invalid rule';

  @override
  String get auxHighlightSaveFailed => 'Save failed or authorization expired';

  @override
  String get auxHighlightRegex => 'Regex';

  @override
  String get auxHighlightLiteral => 'Literal';

  @override
  String get auxHighlightWholeLine => 'Whole line';

  @override
  String get auxHighlightSegment => 'Match only';

  @override
  String get auxHighlightRaise => 'Raise priority';

  @override
  String get auxHighlightDelete => 'Delete rule';

  @override
  String get auxHighlightPatternLabel => 'Text or regular expression';

  @override
  String get auxHighlightRegexExpression => 'Regular expression';

  @override
  String get auxHighlightWholeLineToggle => 'Highlight whole line';

  @override
  String get auxHighlightColorRed => 'Red';

  @override
  String get auxHighlightColorYellow => 'Yellow';

  @override
  String get auxHighlightColorTeal => 'Teal';

  @override
  String get auxHighlightColorBlue => 'Blue';

  @override
  String get auxHighlightColorPurple => 'Purple';

  @override
  String get auxHighlightAddPreview => 'Add and preview';

  @override
  String get auxHighlightSave => 'Save rules';

  @override
  String get auxHighlightBuiltinTitle => 'Built-in categories';

  @override
  String get auxHighlightBuiltinGeneral => 'General rules';

  @override
  String get auxHighlightBuiltinSpecialized => 'Command-output only';

  @override
  String get auxHighlightBuiltinRegex => 'Regex';

  @override
  String get auxHighlightBuiltinLiteralWords => 'Literal words';

  @override
  String get auxHighlightBuiltinStructured => 'Structured';

  @override
  String get auxHighlightBuiltinStructuredHint =>
      'Colour source for the structured line parser; applied to recognised command output and prompt input.';

  @override
  String get auxHighlightBuiltinSpecializedHint =>
      'Colour source for command-output role parsing; it does not match text on its own.';

  @override
  String get auxHighlightBuiltinHostHint =>
      'Built-in categories use the global settings; per-host rules only replace custom rules.';

  @override
  String get auxImportIncludeLocalOnly =>
      'Include is currently supported only for local file directories';

  @override
  String get auxImportChooseScopeFailed =>
      'Could not choose the folder, or authorization expired';

  @override
  String get auxImportWindowClosed => 'The window was closed';

  @override
  String get auxImportIncludeLocalFile => 'Include supports local files only';

  @override
  String get auxImportReadFailed =>
      'Reading or parsing failed; existing configuration was not changed';

  @override
  String get auxImportCommitFailed =>
      'Import failed; existing configuration was kept';

  @override
  String get auxImportConflictSuffix => ' (imported)';

  @override
  String get auxImportBackToHosts => 'Back to hosts';

  @override
  String get auxImportTitle => 'Import host configuration';

  @override
  String get auxImportChooseIncludeDir =>
      'Choose allowed Include folder (optional)';

  @override
  String auxImportAllowedDir(String path) {
    return 'Allowed folder: $path';
  }

  @override
  String get auxImportIncludeInfo =>
      'Only the top-level Include in the file is expanded; relative paths and ~/ are rooted at the chosen folder. Choose the .ssh folder for a normal user configuration. Conditional Include, escaping paths, or loops stop the preview.';

  @override
  String get auxImportChooseFile => 'Choose configuration file';

  @override
  String get auxImportInfo =>
      'Only the host fields shown in the preview are imported. Passwords and private keys are not read automatically; hosts with the same name are both kept.';

  @override
  String get auxImportNyaTermInfo =>
      'Supports SSH/Telnet hosts from NyaTerm version 1 JSON and encrypted .nya backups. Encrypted backups ask for the file password; readable host and credential references are mapped to the new hosts. OTP, certificates, proxies, extra accounts and unresolved references are skipped with warnings. Existing hosts and credentials are not overwritten.';

  @override
  String get auxImportWindTermInfo =>
      'Supports SSH/Telnet hosts from WindTerm user.sessions. Encrypted login information and credential references must be configured manually.';

  @override
  String auxImportHostsReady(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hosts can be imported',
      one: '1 host can be imported',
      zero: 'No hosts to import',
    );
    return '$_temp0';
  }

  @override
  String auxImportWarnings(int count) {
    return '$count items were not imported or need confirmation';
  }

  @override
  String auxImportHostSubtitle(String protocol, String target, int jumps) {
    return '$protocol · $target · jumps: $jumps';
  }

  @override
  String get auxImportImporting => 'Importing…';

  @override
  String get auxImportCommit => 'Import previewed hosts';

  @override
  String get auxLogsTitle => 'Terminal logging settings';

  @override
  String get auxLogsIntro =>
      'New connections are recorded automatically by default. Settings and regex rules are stored locally in the encrypted vault and never synchronized. Redaction rules apply to logs opened next time and do not modify existing logs. Retention and per-host size cleanup apply immediately; active logs can be cleaned up after they stop.';

  @override
  String get auxLogsEnabled => 'Automatically record session logs';

  @override
  String get auxLogsEnabledHelp =>
      'Recording starts after a new connection is established. When off, new connections are not recorded automatically; you can still start logging manually from the session tools menu.';

  @override
  String get auxLogsRetention => 'Retention';

  @override
  String auxLogsDays(int days) {
    return '$days days';
  }

  @override
  String get auxLogsMaxTotal => 'Log limit per host';

  @override
  String get auxLogsRedact => 'Redact with regex rules';

  @override
  String get auxLogsSecretsLabel => 'Redaction regex rules (one per line)';

  @override
  String get auxLogsSecretsHelp =>
      'Up to 32 rules, 256 characters each; each must compile and must not match an empty string. Matches do not span lines; unmatched content is still recorded.';

  @override
  String get auxLogsRedactNote =>
      'Each match is replaced by a random <…> string; the original length is not preserved. Matches do not span lines; a line over 4096 characters is matched in segments, so a match split across segments can be missed. Redaction affects logs only and does not change the terminal display.';

  @override
  String get auxLogsSaveFailed =>
      'Saving or cleanup failed; check the logging settings';

  @override
  String get auxLogsSave => 'Save settings';

  @override
  String get auxQuickSwitchTitle => 'Quick switch';

  @override
  String get auxQuickSwitchClose => 'Close quick switch';

  @override
  String get auxQuickSwitchSearch => 'Search sessions, hosts, or actions';

  @override
  String get auxQuickSwitchNoMatches =>
      'No matches. Try a name, address, or group.';

  @override
  String get auxQuickSwitchFooter => '↑ ↓ select · Enter open · Esc close';

  @override
  String get auxSensitivePasswordLabel => 'Current master password';

  @override
  String get auxSensitivePolicyChanged => 'Protection settings changed';

  @override
  String get auxSensitiveAuthFailed =>
      'The master password is incorrect or authorization expired. Try again.';

  @override
  String get auxSensitiveVerifyChange =>
      'Verify the current master password to change reauthentication';

  @override
  String get auxSensitiveChangeFailed =>
      'Protection was not changed. Check the current master password or reopen settings.';

  @override
  String get auxSensitiveTitle => 'Sensitive action reauthentication';

  @override
  String get auxSensitiveIntro =>
      'Every action is enabled by default and takes effect after a master password is set. Changing a switch requires the current master password. Turning one off only skips that reauthentication; the vault and logs stay encrypted, and app locking and sync verification still apply. Normal connections do not add a master password prompt.';

  @override
  String get auxSensitiveNeedMaster =>
      'Return to settings and create a master password first; purely local use can continue without one.';

  @override
  String get auxSerialTitle => 'Serial terminal';

  @override
  String get auxSerialIntro =>
      'Profiles are stored on this device only and device paths are not synchronized. Load a profile, then open the serial connection.';

  @override
  String auxSerialLoad(String name) {
    return 'Load: $name';
  }

  @override
  String auxSerialDeleteProfile(String name) {
    return 'Delete $name';
  }

  @override
  String get auxSerialProfileName => 'Profile name';

  @override
  String get auxSerialSaveProfile => 'Save current profile';

  @override
  String get auxSerialChooseDevice => 'Choose a device or enter its path';

  @override
  String get auxSerialRefreshDevices => 'Refresh devices';

  @override
  String get auxSerialDevicePath => 'Device path';

  @override
  String get auxSerialDeviceHint => '/dev/ttyUSB0 or COM3';

  @override
  String get auxSerialBaud => 'Baud rate';

  @override
  String get auxSerialDataBits => 'Data bits';

  @override
  String get auxSerialStopBits => 'Stop bits';

  @override
  String get auxSerialParity => 'Parity';

  @override
  String get auxSerialFlow => 'Flow control';

  @override
  String get auxSerialNone => 'None';

  @override
  String get auxSerialOdd => 'Odd';

  @override
  String get auxSerialEven => 'Even';

  @override
  String get auxSerialMark => 'Mark';

  @override
  String get auxSerialSpace => 'Space';

  @override
  String get auxSerialLoadFailed =>
      'The profile could not be read, or authorization expired';

  @override
  String get auxSerialReplaceTitle => 'Replace serial profile?';

  @override
  String auxSerialReplaceBody(String name) {
    return 'This replaces the parameters saved on this device for “$name”.';
  }

  @override
  String get auxSerialSaved => 'Profile saved';

  @override
  String get auxSerialSaveFailed => 'Save failed or authorization expired';

  @override
  String get auxSerialDeleteTitle => 'Delete serial profile?';

  @override
  String auxSerialDeleteBody(String name) {
    return 'Delete the local profile “$name”.';
  }

  @override
  String get auxSerialDeleteFailed => 'Delete failed or authorization expired';

  @override
  String get auxSerialOpen => 'Open serial port';

  @override
  String get auxSerialInvalid =>
      'Enter valid serial parameters and confirm the app is unlocked';

  @override
  String get auxServerStatusTitle => 'Server status';

  @override
  String get auxServerStatusConnectingProbe => 'Establishing sampling channel…';

  @override
  String get auxServerStatusDisconnectedPaused =>
      'The connection is closed; the status panel is paused';

  @override
  String get auxServerStatusUnsupported =>
      'Server status is not supported for this session (SSH/Mosh only)';

  @override
  String get auxServerStatusPaused => 'Panel paused';

  @override
  String get auxServerStatusDisconnected => 'The connection is closed';

  @override
  String get auxServerStatusMemory => 'Memory';

  @override
  String auxServerStatusUptime(String uptime) {
    return 'Uptime $uptime';
  }

  @override
  String get auxServerStatusLoading => 'Collecting…';

  @override
  String auxServerStatusProcessCount(int count) {
    return '$count items · up to 50 rows';
  }

  @override
  String get auxServerStatusCollapsed =>
      'Collapsed by default · collect after expanding';

  @override
  String get auxServerStatusProcesses => 'Processes';

  @override
  String get auxServerStatusNoProcesses => 'No processes to show';

  @override
  String get auxServerStatusExpandProcesses =>
      'Expand to read the process list';

  @override
  String auxServerStatusDockerCount(int count) {
    return '$count containers · up to 50 rows';
  }

  @override
  String get auxServerStatusNoContainers => 'No running containers';

  @override
  String get auxServerStatusExpandContainers =>
      'Expand to read the container list';

  @override
  String get auxServerStatusRetry => 'Retry';

  @override
  String get auxSnippetsSessionChanged => 'The session changed';

  @override
  String get auxSnippetsInvalid =>
      'Enter a name; a snippet cannot exceed 64 KiB';

  @override
  String get auxSnippetsDeleted => 'Deleted';

  @override
  String get auxSnippetsSaved => 'Saved';

  @override
  String get auxSnippetsFailed =>
      'The action did not complete. Check the content or reopen snippets.';

  @override
  String get auxSnippetsNotConnected => 'Not connected';

  @override
  String get auxSnippetsSessionUnavailable =>
      'The session is unavailable. Reconnect before opening snippets.';

  @override
  String get auxSnippetsTitle => 'Command snippets';

  @override
  String get auxSnippetsSearch => 'Search groups or names';

  @override
  String get auxSnippetsAll => 'All';

  @override
  String get auxSnippetsUngrouped => 'Ungrouped';

  @override
  String get auxSnippetsNameLabel => 'Group / name';

  @override
  String get auxSnippetsNameHint => 'Maintenance / check disk';

  @override
  String get auxSnippetsBodyLabel => 'Preview and edit before sending';

  @override
  String get auxSnippetsNote =>
      'Pasting sends the currently visible content; if a snippet contains line breaks, the remote side may execute immediately. No carriage return is appended.';

  @override
  String get auxSnippetsDelete => 'Delete';

  @override
  String get auxSnippetsSave => 'Save snippet';

  @override
  String get auxSnippetsPaste => 'Paste into current session';

  @override
  String get auxSplitDragLabel => 'Drag to resize the split';

  @override
  String get auxSyncTitle => 'WebDAV encrypted sync';

  @override
  String get auxSyncDescription =>
      'Synchronizes hosts, groups, passwords, private keys, and snippets. Appearance preferences and host key trust stay on this device.';

  @override
  String get auxSyncUrlLabel => 'HTTPS file address';

  @override
  String get auxSyncUrlHint => 'https://example.com/dav/salp.vault';

  @override
  String get auxSyncUrlInfo =>
      'Enter a sync address inside an existing folder; the app creates an adjacent encrypted version folder. Existing old files are left untouched, so upgrade every device first.';

  @override
  String get auxSyncUsernameLabel => 'WebDAV username';

  @override
  String get auxSyncPasswordLabel => 'WebDAV password or app password';

  @override
  String get auxSyncCredentialNote =>
      'Connection settings are stored only in the local encrypted vault. The server can see only the size and modification time of encrypted files.';

  @override
  String get auxSyncPrepareTitle => 'Prepare sync';

  @override
  String get auxSyncPrepareDescription =>
      'Selecting “Save connection and preview” saves the settings above and connects to the server to read encrypted records.';

  @override
  String get auxSyncMasterLabel => 'App master password';

  @override
  String get auxSyncRemoteMasterLabel =>
      'New remote master password (usually blank)';

  @override
  String get auxSyncMasterNote =>
      'After another device changes the master password, enter the new password here; after a successful sync this device switches to it too. The master password is never stored or sent to the server.';

  @override
  String get auxSyncPreviewTitle => 'Sync preview';

  @override
  String auxSyncPreviewSummary(int local, int remote, int conflicts) {
    return '$local local records · $remote remote records · $conflicts conflicts';
  }

  @override
  String get auxSyncPreviewNote =>
      'Independent changes merge automatically. Conflicts must be resolved one by one; both sides are backed up encrypted before upload.';

  @override
  String auxSyncBranchInfo(String branch, int remaining) {
    return '$branch\nThe left side is the local and confirmed merge result; the right side is this remote branch. $remaining branches remain; upload happens after all are confirmed.';
  }

  @override
  String get auxSyncReveal =>
      'Show details (including passwords and private keys)';

  @override
  String get auxSyncNoConflicts => 'No conflicts; ready to sync';

  @override
  String get auxSyncLocalConfirmed => 'Local and confirmed branches';

  @override
  String get auxSyncLocalVersion => 'Local version';

  @override
  String get auxSyncChooseVersion => 'Choose the version to keep';

  @override
  String get auxSyncKeepMerged => 'Keep the current merge result';

  @override
  String get auxSyncKeepLocal => 'Keep local';

  @override
  String get auxSyncTakeBranch => 'Use this branch';

  @override
  String get auxSyncKeepRemote => 'Keep remote';

  @override
  String get auxSyncBackupTitle => 'Local encrypted backups';

  @override
  String get auxSyncRestoreBackup => 'Restore sync backup';

  @override
  String get auxSyncNoBackup =>
      'No records yet. Both sides are saved before sync, and restoring changes only local records.';

  @override
  String get auxSyncMigrate => 'Migrate to a new sync address';

  @override
  String get auxSyncReprepare => 'Preview again';

  @override
  String get auxSyncBusy => 'Working…';

  @override
  String get auxSyncPrepare => 'Save connection and preview';

  @override
  String get auxSyncNextBranch => 'Confirm and process the next branch';

  @override
  String get auxSyncCommit => 'Sync confirmed versions';

  @override
  String get auxSyncPageClosed => 'The sync page is closed';

  @override
  String get auxSyncDiscardTitle => 'Discard unsubmitted sync information?';

  @override
  String get auxSyncDiscardBody =>
      'Closing does not save connection settings or connect to the server.';

  @override
  String get auxSyncContinueEditing => 'Continue editing';

  @override
  String get auxSyncDiscard => 'Discard changes';

  @override
  String get auxSyncNeedMaster =>
      'Create a master password in security settings first';

  @override
  String get auxSyncWrongMaster => 'Incorrect master password';

  @override
  String get auxSyncPreviewFailed =>
      'Could not complete the sync preview. Check the connection and authorization.';

  @override
  String get auxSyncCompleted =>
      'Sync complete; pre-sync versions of both sides are saved in local encrypted backups';

  @override
  String get auxSyncCommitFailed =>
      'Sync did not complete; local data and both backups are retained. Preview again to verify the remote state.';

  @override
  String get auxSyncMigrated =>
      'A new sync address has been filled in. Enter the master password and preview to publish current local records to the new address; all history at the old address is retained. Other devices must switch to this new address and preview to merge their offline changes.';

  @override
  String get auxSyncRestored =>
      'Local records restored. The pre-restore version can be undone; the remote side is unchanged.';

  @override
  String get auxSyncDeletedEntry => 'Delete this entry';

  @override
  String auxSyncHostSummary(
    String name,
    String endpoint,
    String group,
    String jumps,
  ) {
    return '$name\n$endpoint\nGroup: $group\nJumps: $jumps\nCredentials hidden';
  }

  @override
  String get auxSyncSnippetHidden =>
      'Snippet content is hidden; show details to compare it';

  @override
  String get auxSyncAuthExpired =>
      'Preview authorization expired. Reopen sync.';

  @override
  String get auxRestoreFailed =>
      'Restore did not complete; current data is kept. Try again.';

  @override
  String auxRestoreHost(String name) {
    return 'Host: $name';
  }

  @override
  String auxRestoreSnippet(String name) {
    return 'Snippet: $name';
  }

  @override
  String get auxRestoreTitle => 'Restore local backup';

  @override
  String get auxRestoreIntro =>
      'The selected version replaces local hosts, credentials, and snippets. The pre-restore version is kept so you can undo the restore here. The next sync still requires preview confirmation.';

  @override
  String auxRestoreBackupTime(String time) {
    return 'Backup time: $time';
  }

  @override
  String auxRestoreBackupSource(String source) {
    return 'Backup source: $source';
  }

  @override
  String get auxRestoreVersionLabel => 'Choose version';

  @override
  String get auxRestoreVersionLocal => 'Local version before sync';

  @override
  String get auxRestoreVersionRemote => 'Remote version before sync';

  @override
  String get auxRestoreVersionUndo => 'Version before restore (undo restore)';

  @override
  String auxRestoreVersionBranch(int index) {
    return 'Remote branch before sync $index';
  }

  @override
  String auxRestoreCounts(int added, int changed, int removed) {
    return 'Added $added · changed $changed · removed $removed';
  }

  @override
  String get auxRestoreHidden => 'Credentials and snippet content are hidden.';

  @override
  String auxRestoreMore(int count) {
    return '$count more changes';
  }

  @override
  String get auxRestoreMasterLabel => 'Current app master password';

  @override
  String get auxRestoreBusy => 'Restoring…';

  @override
  String get auxRestoreCommit => 'Replace local records';

  @override
  String get auxTerminalSelectFirst => 'Select terminal output first';

  @override
  String get auxTerminalCopied => 'Copied the selection';

  @override
  String get auxTerminalClipboardWriteFailed =>
      'Could not write to the clipboard. Try again.';

  @override
  String get auxTerminalClipboardEmpty => 'The clipboard has no text to paste';

  @override
  String get auxTerminalClipboardReadFailed =>
      'Could not read the clipboard. Try again.';

  @override
  String get auxTerminalCopy => 'Copy selection';

  @override
  String get auxTerminalPaste => 'Paste';

  @override
  String get auxTerminalSelectAll => 'Select all output';

  @override
  String get auxTerminalSearch => 'Find output';

  @override
  String get auxTerminalNoMatches => 'No matches';

  @override
  String get auxTerminalCaseSensitive => 'Match case';

  @override
  String get auxTerminalPreviousMatch => 'Previous match (Shift+Enter)';

  @override
  String get auxTerminalNextMatch => 'Next match (Enter)';

  @override
  String get auxTerminalCloseSearch => 'Close search (Esc)';

  @override
  String get auxTerminalSearchHint => 'Find in terminal output';

  @override
  String get auxVncHideKeyboard => 'Hide keyboard';

  @override
  String get auxVncShowKeyboard => 'Show keyboard';

  @override
  String get auxVncScaleNote =>
      'The screen scales with the window · clipboard and redirected files are not synchronized';

  @override
  String auxTrayOpen(String app) {
    return 'Open $app';
  }

  @override
  String get auxTrayQuit => 'Quit';

  @override
  String get duplicateLaunchTitle => 'salp is already running';

  @override
  String get duplicateLaunchDescription =>
      'An existing salp instance is hidden in the tray. Choose what to do with its window.';

  @override
  String get duplicateLaunchClose => 'Close prompt';

  @override
  String get duplicateLaunchOpen => 'Open existing salp';

  @override
  String get duplicateLaunchRemember => 'Remember my choice next time';

  @override
  String get mcpErrorAndroidUnsupported => 'MCP is not available on Android';

  @override
  String get mcpErrorAlreadyRunning =>
      'MCP is already running or changing state';

  @override
  String get mcpErrorInvalidListen => 'Enter a valid listen IP and port';

  @override
  String get mcpErrorNonLoopbackConfirmation =>
      'Listening on a non-loopback address requires confirming the plaintext risk';

  @override
  String get mcpErrorAllowedHosts =>
      'Allowed hosts must be explicit IPs or domain names without port, wildcard, or path';

  @override
  String get mcpErrorHostScopeMixed =>
      'ALL must be the only host in an agent\'s host scope';

  @override
  String get mcpErrorStartCancelled => 'MCP startup was cancelled';

  @override
  String get mcpErrorLocked => 'Unlock salp to continue';

  @override
  String get mcpErrorStopped => 'MCP service has stopped';

  @override
  String get mcpErrorAgentRevoked => 'Agent authorization has been revoked';

  @override
  String get mcpErrorUnauthorized => 'Valid MCP credentials are required';

  @override
  String get mcpErrorHostOrigin => 'Host/Origin is not allowed';

  @override
  String get mcpErrorNoEndpoint => 'No such endpoint';

  @override
  String get mcpErrorTooManyRequests => 'Too many requests';

  @override
  String get mcpErrorRequestTooLarge => 'Request exceeds the 128 KiB limit';

  @override
  String get mcpErrorInvalidJsonRpc => 'Invalid JSON-RPC format';

  @override
  String get mcpErrorClientContextExpired =>
      'MCP client context expired; initialize again';

  @override
  String get mcpErrorClientContextLimit =>
      'Client context limit reached; restart the service';

  @override
  String get mcpErrorUnsupportedMethod => 'Unsupported MCP method';

  @override
  String get mcpErrorOperationFailed =>
      'MCP operation failed; nothing is retried automatically';

  @override
  String get mcpErrorAuditUnavailable =>
      'MCP audit storage is full or unwritable; restart MCP';

  @override
  String get mcpErrorScope => 'Target is outside this agent\'s authorization';

  @override
  String get mcpErrorProtocol =>
      'MCP supports dedicated SSH/Mosh sessions only';

  @override
  String get mcpErrorSessionChanged =>
      'Session context changed; request the operation again';

  @override
  String get mcpErrorStructuredNeedsSsh =>
      'Structured tools require a dedicated SSH session';

  @override
  String get mcpErrorUnsupportedArgs =>
      'Contains unsupported arguments; local file paths are not allowed';

  @override
  String get mcpErrorInputSize => 'Input must be 1-65536 bytes';

  @override
  String get mcpErrorToolMissing => 'Tool does not exist';

  @override
  String get mcpErrorNotApproved => 'Operation was not approved';

  @override
  String get mcpErrorSessionBusy =>
      'This agent session has an operation in progress; wait for its result';

  @override
  String get mcpErrorSessionLimit => 'Agent session limit of 16 reached';

  @override
  String get mcpErrorNotConnected => 'Session is not connected';

  @override
  String get mcpErrorApprovalChanged => 'Approval context changed';

  @override
  String get mcpErrorCommandOwnership =>
      'Command does not belong to this agent session';

  @override
  String get mcpErrorStructuredConnection =>
      'Structured operations require a connected dedicated SSH session';

  @override
  String get mcpErrorCommandLimit =>
      'Close old commands first; at most 16 can be retained';

  @override
  String get mcpErrorCommandInvalid =>
      'Command must be 1-32768 bytes and contain no NUL';

  @override
  String get mcpErrorCommandTimeout =>
      'Command submission timed out with unknown outcome; nothing is retried automatically';

  @override
  String get mcpErrorFileTimeout =>
      'File operation timed out and may be partially complete; nothing is retried automatically';

  @override
  String get mcpErrorUploadLimit =>
      'At most 4 uploads can be retained; finish or cancel one first';

  @override
  String get mcpErrorUploadManifest =>
      'A 0-64 MiB length and lowercase SHA-256 are required';

  @override
  String get mcpErrorUploadOwnership =>
      'Upload does not belong to this session';

  @override
  String get mcpErrorUploadExpired =>
      'Upload expired; cancel the temporary file explicitly and start again';

  @override
  String get mcpErrorUploadOffset =>
      'Upload offset or length is invalid; send at most 64 KiB in order';

  @override
  String get mcpErrorUploadTempChanged => 'Remote temporary file changed';

  @override
  String get mcpErrorUploadIncomplete =>
      'Upload is incomplete and will not be committed';

  @override
  String get mcpErrorUploadDigest =>
      'SHA-256 verification failed; nothing is committed';

  @override
  String get mcpErrorUploadTempType =>
      'Remote temporary file length or type changed';

  @override
  String get mcpErrorUploadTempGrew =>
      'Remote temporary file grew; nothing is committed';

  @override
  String get mcpErrorUploadRemoteDigest =>
      'Remote file SHA-256 or length mismatch; nothing is committed';

  @override
  String get mcpErrorListOffset => 'Directory offset must be 0-10000';

  @override
  String get mcpErrorReadRange =>
      'Read range is invalid; at most 64 KiB per call';

  @override
  String get mcpErrorRegularOnly => 'Only regular files can be read';

  @override
  String get mcpErrorWriteSize => 'A single file write is limited to 64 KiB';

  @override
  String get mcpErrorOverwriteBool => 'overwrite must be a boolean';

  @override
  String get mcpErrorNoPosixRename =>
      'Server does not advertise posix-rename@openssh.com version 1; atomic overwrite is unavailable';

  @override
  String get mcpErrorOverwriteSource =>
      'Overwrite move allows only regular files or symbolic links; directories and special files are not moved';

  @override
  String get mcpErrorOverwriteTarget =>
      'Overwrite target allows only regular files or symbolic links; directories and special files are not deleted';

  @override
  String get mcpErrorBatchSize => 'Batch operations must contain 1-100 items';

  @override
  String get mcpErrorBatchEntry => 'Batch entry is invalid';

  @override
  String get mcpErrorBatchKind => 'Only move or remove is supported';

  @override
  String get mcpErrorBatchArgs => 'Batch entry arguments are invalid';

  @override
  String mcpErrorPathChoice(String key) {
    return 'Provide exactly one of $key or ${key}Base64';
  }

  @override
  String get mcpErrorRemotePath =>
      'Remote path must be 1-4096 bytes and contain no NUL';

  @override
  String get mcpErrorOutputOffset => 'Output offset is invalid';

  @override
  String get mcpExecutionInterrupted => 'Transfer interrupted';

  @override
  String get mcpExecutionSent => 'Sent';

  @override
  String get mcpExecutionSending => 'Sending';

  @override
  String get mcpExecutionInteractiveUnknown =>
      'interactive output region; command completion unknown';

  @override
  String get mcpExecutionWaiting => 'Waiting for execution result…';

  @override
  String get mcpExecutionInterruptedUnknown => 'Interrupted · outcome unknown';

  @override
  String get mcpExecutionExitUnknown => 'Exit status unknown';

  @override
  String mcpExecutionExit(int code) {
    return 'exit $code';
  }

  @override
  String mcpExecutionHeader(String agent, int sequence, String client) {
    return '$agent #$sequence · $client';
  }

  @override
  String get mcpExecutionTruncated => 'Output truncated (256 KiB)';

  @override
  String mcpApprovalTitle(String agent) {
    return '$agent requests an operation';
  }

  @override
  String mcpApprovalSession(String sessionId) {
    return 'Dedicated session $sessionId';
  }

  @override
  String mcpApprovalBytes(int count) {
    return 'Bytes: $count. Invisible bytes and backslashes are shown as \\xHH. Approval applies only to this exact input.';
  }

  @override
  String get mcpApprovalWarning =>
      'Remote commands may modify data or use remote networks and credentials. This approval expires after lock, manual input, or session changes.';

  @override
  String get mcpDeny => 'Deny';

  @override
  String get mcpApproveOnce => 'Approve once';

  @override
  String get mcpNameRequired => 'Enter an agent name and select a host scope';

  @override
  String get mcpYoloTitle =>
      'Allow these hosts without per-operation approval?';

  @override
  String get mcpYoloBody =>
      'YOLO applies globally to every agent. Agents can send arbitrary remote commands that may delete data or access remote networks; host keys and app lock still apply.';

  @override
  String get mcpCreated => 'Created; it can access only the selected hosts';

  @override
  String get mcpCreateFailed => 'Creation failed or the authorization expired';

  @override
  String get mcpInvalidPort => 'Invalid port';

  @override
  String get mcpInvalidListenIp => 'Enter a valid listen IP';

  @override
  String get mcpNonLoopbackTitle =>
      'Allow plaintext listening on a non-loopback address?';

  @override
  String mcpNonLoopbackBody(String ip, int port, String hosts) {
    return 'Listening on $ip:$port lets other devices connect. HTTP sends agent keys, commands, and output in plaintext, so a passive listener may gain remote operation authority. Do not expose this directly to the internet. Allowed host headers: $hosts.';
  }

  @override
  String get mcpServiceOpFailed =>
      'Service operation failed; check the address, port, and authorization state';

  @override
  String get mcpTitle => 'MCP service and clients';

  @override
  String get mcpIntro =>
      'Listens on 127.0.0.1:7789 by default and requires a header key. Non-loopback listening needs separate confirmation. Agents use dedicated terminals and independent SSH/SFTP channels and cannot operate a local shell, serial port, or arbitrary local files. One global approval level applies to every agent. The service is off by default. The audit log records metadata only, is encrypted locally for 7 days, and totals about 20 MiB.';

  @override
  String get mcpListenIpLabel => 'Listen IP';

  @override
  String get mcpPortLabel => 'Port (0 lets the system assign one)';

  @override
  String get mcpAllowedHostsLabel => 'Actual access host names or IPs';

  @override
  String get mcpAllowedHostsHelper =>
      'Comma-separated, no port. Loopback listeners derive localhost automatically; when listening on 0.0.0.0 or ::, enter the actual access addresses. Host and Origin checks are derived from the listen address.';

  @override
  String get mcpStop => 'Stop MCP and close agent sessions';

  @override
  String get mcpStart => 'Start MCP';

  @override
  String get mcpViewAudit => 'View local audit';

  @override
  String mcpAgentSummary(String mode, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hosts',
      one: '1 host',
      zero: 'no hosts',
    );
    return '$mode · $_temp0';
  }

  @override
  String get mcpRevokeAgent => 'Revoke agent';

  @override
  String get mcpRevokeFailed => 'Revocation did not complete; try again';

  @override
  String get mcpNewAgentLabel => 'New agent name';

  @override
  String get mcpKeepOnSystemLock =>
      'Keep MCP available while the screen is locked';

  @override
  String get mcpKeepOnSystemLockHelper =>
      'Authorized MCP clients can still run remote commands within their permissions. The local window and interactive input stay locked. Manual locks and master password prompts still pause MCP.';

  @override
  String get mcpGlobalModeLabel => 'Global permission level';

  @override
  String get mcpGlobalModeHelper =>
      'Applies to every agent on its next operation. Approve asks for every action, Smart skips structured reads only, and YOLO skips per-operation approval.';

  @override
  String get mcpModeApprove => 'Approve every operation';

  @override
  String get mcpModeSmart => 'Smart: reads need no approval, input still does';

  @override
  String get mcpModeYolo => 'YOLO: no per-operation approval';

  @override
  String get mcpModeChangeFailed =>
      'Could not change the global permission level; try again';

  @override
  String get mcpHostScopeLabel =>
      'Allowed hosts (editable after creation; unlock management first)';

  @override
  String get mcpAllHostsOption => 'All hosts (including future ones)';

  @override
  String get mcpAllHostsWarning =>
      'Risk: this agent can operate every current and future host in the vault. Do not use it unless the agent is fully trusted.';

  @override
  String get mcpAgentAllHosts => 'All hosts';

  @override
  String mcpAgentHostCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hosts',
      one: '1 host',
      zero: 'No hosts',
    );
    return '$_temp0';
  }

  @override
  String mcpDeletedHostCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count deleted hosts',
      one: '1 deleted host',
    );
    return '$_temp0';
  }

  @override
  String get mcpDeletedHost => 'Deleted host';

  @override
  String get mcpEditScope => 'Edit host scope';

  @override
  String get mcpSaveScope => 'Save host scope';

  @override
  String get mcpCleanDeletedHosts => 'Remove deleted host entries';

  @override
  String get mcpScopeUpdated => 'Host scope updated';

  @override
  String get mcpScopeEditFailed =>
      'Could not update the host scope; unlock management and try again';

  @override
  String get mcpCreatedAllHosts =>
      'Created; it can access all current and future hosts';

  @override
  String get mcpCreateAgent => 'Create agent and random key';

  @override
  String get mcpTokenWarning =>
      'Save this key and use it in the Authorization header. It is shown only for this creation.';

  @override
  String get mcpCopyKey => 'Copy key';

  @override
  String get mcpClose => 'Close';

  @override
  String get storageHostAddressInvalid => 'Enter a valid host address and port';

  @override
  String get storageHostUsernameRequired => 'Username cannot be empty';

  @override
  String get storageHostJumpPathInvalid =>
      'The jump path is invalid or forms a loop';

  @override
  String get storageFileTooLarge => 'The file exceeds the size limit';

  @override
  String get storageHostKeyInvalid => 'Invalid host key';

  @override
  String get storageDocumentCreateFailed => 'Unable to create the target file';

  @override
  String get storageDocumentsPickerBusy => 'A file picker is already open';

  @override
  String get storageDocumentsPickerUnavailable =>
      'Unable to open the directory picker';

  @override
  String get storageDocumentsConflict => 'The target already exists';

  @override
  String get storageDocumentsIoFailed =>
      'File operation failed; check access or available space';

  @override
  String get storageDocumentsPermission => 'Unable to retain directory access';

  @override
  String get storageDocumentsClosed => 'The window was closed';

  @override
  String get storageDocumentsFailed => 'File operation failed';

  @override
  String get storageDownloadCommitDenied =>
      'Unable to commit the download: the target already exists or the filesystem refused the operation';

  @override
  String get storageDownloadCommitUnsupported =>
      'Unable to commit the download: the target already exists or the filesystem does not support hard links';

  @override
  String get storageBackgroundRequestCancelled =>
      'Background request was cancelled';

  @override
  String get storageBackgroundUrlScheme =>
      'Enter an HTTP or HTTPS image address';

  @override
  String get storageBackgroundTooManyRedirects =>
      'Too many image address redirects';

  @override
  String get storageBackgroundRedirectInvalid =>
      'The redirect address is invalid';

  @override
  String get storageBackgroundHttpFailure =>
      'The image server did not return a successful response';

  @override
  String get storageBackgroundTooLarge => 'The image exceeds 10 MiB';

  @override
  String get storageBackgroundFetchFailed => 'Unable to fetch the image';

  @override
  String get storageBackgroundUnsupportedImage =>
      'Only PNG, JPEG, and static WebP images are supported';

  @override
  String get storageBackgroundTooManyPixels => 'The image exceeds 25 MP';

  @override
  String get storageBackgroundAnimated => 'Choose a static image';

  @override
  String get storageHighlightRuleLength => 'A rule must be 1–256 characters';

  @override
  String get storageHighlightRuleInvalidRegex => 'Invalid regular expression';

  @override
  String get storageHighlightTooManyRules => 'At most 64 rules';

  @override
  String get storageHighlightParseFailed => 'Rule parsing failed';

  @override
  String get storageHighlightWorkerFailed =>
      'Rule evaluation timed out or failed; rule coloring is disabled for this session while the terminal keeps running';

  @override
  String get storageMasterPasswordTooShort =>
      'The master password must be at least 8 characters';

  @override
  String get storageSessionLogTooLarge => 'Log file is too large';

  @override
  String get storageSessionLogTruncated =>
      'The end of the log file is incomplete';

  @override
  String get storageSessionLogRecordTruncated => 'A log record is incomplete';

  @override
  String get storageFontCollectionInvalid => 'Invalid font collection';

  @override
  String get storageFontCollectionIndexInvalid =>
      'Invalid font collection index';

  @override
  String get storageFontFileTooLarge => 'The font file is too large';

  @override
  String get storageFontListFailed => 'Unable to read the system font list';

  @override
  String get storageLogPolicyInvalid =>
      'Invalid log rules: at most 32 rules, each 1–256 characters';

  @override
  String storageLogRuleRegexInvalid(int index) {
    return 'Rule $index is not a valid regular expression';
  }

  @override
  String storageLogRuleEmptyMatch(int index) {
    return 'Rule $index matches an empty string';
  }

  @override
  String storageLogPolicyDescriptionRedacted(
    int ruleCount,
    int totalMiB,
    int retentionDays,
  ) {
    return 'Redacts with $ruleCount regex rules (each match becomes a random <…>, and matches do not span lines); stored encrypted only on this device and never synced; at most $totalMiB MiB of logs per host, kept for $retentionDays days. At the per-host limit, the oldest stopped logs for that host are removed; an active log rolls over to a new file and keeps recording.';
  }

  @override
  String storageLogPolicyDescriptionPlain(int totalMiB, int retentionDays) {
    return 'No redaction; raw output is recorded; stored encrypted only on this device and never synced; at most $totalMiB MiB of logs per host, kept for $retentionDays days. At the per-host limit, the oldest stopped logs for that host are removed; an active log rolls over to a new file and keeps recording.';
  }

  @override
  String storageImportEntryContext(int index) {
    return 'Item $index';
  }

  @override
  String storageImportEntryInvalid(String context) {
    return '$context format is invalid';
  }

  @override
  String storageImportProtocolConflict(String context) {
    return '$context: protocol markers conflict; the item was skipped';
  }

  @override
  String storageImportProtocolUnsupported(String context) {
    return '$context: unsupported or invalid protocol; the item was skipped — configure it manually';
  }

  @override
  String storageImportProtocolUnsupportedNamed(
    String context,
    String protocol,
  ) {
    return '$context: protocol $protocol is unsupported or invalid; the item was skipped — configure it manually';
  }

  @override
  String storageImportRouteUnsupported(String context) {
    return '$context: unsupported routing or network configuration; the item was skipped — configure it manually';
  }

  @override
  String storageImportLoginRouteUnsupported(String context) {
    return '$context: login data contains unsupported routing; the item was skipped';
  }

  @override
  String storageImportLoginUsernameOnly(String context) {
    return '$context: only the plaintext login username was read; credentials were not imported — configure them manually';
  }

  @override
  String storageImportLoginEncrypted(String context) {
    return '$context: encrypted or unreadable login credentials were not imported; unlock them in the source app and configure authentication manually';
  }

  @override
  String storageImportCredentialRefSkipped(String context) {
    return '$context: source credential references were not imported — configure them manually; no other local files are read';
  }

  @override
  String storageImportAuthSkipped(String context) {
    return '$context: source credentials and authentication references were not imported — configure them manually';
  }

  @override
  String storageImportGroupPathInvalid(String context) {
    return '$context: the group path is invalid; the item was skipped';
  }

  @override
  String storageImportUnknownFields(String context, String fields) {
    return '$context: fields not imported: $fields; credentials and commands must be configured manually';
  }

  @override
  String storageImportEntryAddressInvalid(String context) {
    return '$context: the address, username, or port is invalid';
  }

  @override
  String storageImportEntryNoUser(String context) {
    return '$context: no readable username was specified; root is used for now — confirm in the preview';
  }

  @override
  String get storageImportUnsupportedFormat => 'Unsupported import format';

  @override
  String get storageImportNyaVersion =>
      'Only readable NyaTerm JSON version 1 is supported here; encrypted .nya backups use the backup password import path';

  @override
  String get storageImportUnrecognizedStructure =>
      'Unrecognized configuration structure; a sessions/hosts array is required';

  @override
  String get storageImportCredentialsNotImported =>
      'The source credential store and references were not imported; configure passwords, private keys, and passphrases manually. Referenced local files are not read.';

  @override
  String get storageImportRootGroupsSkipped =>
      'Root-level standalone groups were not imported (including empty groups); only group paths declared on sessions are kept.';

  @override
  String storageImportRootFieldsSkipped(String fields) {
    return 'Root-level fields not imported: $fields; field contents and referenced files are not read.';
  }

  @override
  String get storageImportUnterminatedQuote =>
      'Unterminated quote or escape in the configuration';

  @override
  String get storageImportIncludeOutsideRoot =>
      'Include is outside the selected directory';

  @override
  String get storageImportIncludeLimits =>
      'Include exceeded the cycle, depth, or file-count limit';

  @override
  String get storageImportConditionalInclude =>
      'Include inside Host/Match blocks is not expanded yet; move it to the top of the file and retry';

  @override
  String get storageImportIncludeMissingPath => 'Include is missing a path';

  @override
  String get storageImportIncludeVariables =>
      'Include does not support variables or character-set matching yet';

  @override
  String get storageImportIncludeHome =>
      'Include home directory is outside the selected scope';

  @override
  String get storageImportIncludeTooManyEntries =>
      'Include directory has too many entries';

  @override
  String get storageImportIncludeSymlink =>
      'Include symbolic link escapes the selected directory';

  @override
  String get storageImportIncludeTooManyMatches =>
      'Include matched too many files';

  @override
  String storageImportIncludeNoMatch(String pattern) {
    return 'Include $pattern matched no files';
  }

  @override
  String get storageImportIncludeNotFile =>
      'Include target is not a regular file';

  @override
  String get storageImportIncludeExpanded =>
      'Include was expanded inside the selected directory; relative paths and ~/ are rooted there. Line numbers refer to the expanded file. No configuration commands were executed.';

  @override
  String storageImportSyntaxInvalid(int line) {
    return 'Line $line has invalid syntax and was not imported';
  }

  @override
  String storageImportMatchSkipped(int line) {
    return 'Line $line: the Match condition was not imported; following conditional settings are skipped';
  }

  @override
  String storageImportDirectiveUnsupported(int line, String keyword) {
    return 'Line $line: $keyword was not imported';
  }

  @override
  String storageImportDirectiveIdentityFile(int line, String keyword) {
    return 'Line $line: $keyword was not imported; choose the private key manually in the host editor';
  }

  @override
  String storageImportUnresolvedRoute(String alias) {
    return '$alias: contains unresolved routing or Include; the item was skipped — configure it manually';
  }

  @override
  String storageImportInvalidHost(String alias) {
    return '$alias: host or port is invalid; not imported';
  }

  @override
  String storageImportNoUser(String alias) {
    return '$alias: no User specified; root is used for now — confirm in the preview';
  }

  @override
  String storageImportVariablesUnsupported(String alias) {
    return '$alias: configuration variable expansion is not implemented; not imported';
  }

  @override
  String storageImportJumpCycle(String alias) {
    return '$alias: jump hosts form a cycle';
  }

  @override
  String storageImportJumpUndefined(String alias, String jump) {
    return '$alias: jump host $jump is undefined; configure it manually and import again';
  }

  @override
  String storageImportJumpInvalid(String alias) {
    return '$alias: jump path is duplicated or too long';
  }

  @override
  String get storageSyncRemoteChanged =>
      'The remote side was changed by another device; pull again and resolve conflicts';

  @override
  String get storageSyncQuotaExceeded =>
      'Sync history has reached the capacity limit; all complete versions are kept. Migrate to a new file address on the same server to continue syncing';

  @override
  String get storageSyncConflictChoiceRequired =>
      'Choose a version to keep for every conflict';

  @override
  String get storageSyncVaultTooLarge =>
      'The sync vault is too large (limit 16 MiB)';

  @override
  String get storageSyncVaultVersionUnsupported =>
      'Unsupported sync vault version';

  @override
  String get storageSyncSaltInvalid => 'Invalid salt length';

  @override
  String get storageSyncOpenFailed =>
      'The master password is incorrect or the remote vault is damaged; local data was not modified';

  @override
  String get storageSyncUrlInvalid =>
      'Use an HTTPS file address without account information (HTTP is allowed for local testing)';

  @override
  String get storageSyncEtagMissing =>
      'The server did not provide a strong ETag; sync stopped to prevent overwrites';

  @override
  String get storageSyncConditionalUnsupported =>
      'The server does not honor conditional writes; sync stopped and the vault will not be overwritten';

  @override
  String get storageSyncProbeCleanupFailed =>
      'The sync check file could not be cleaned up; sync stopped — check WebDAV write and delete permissions';

  @override
  String storageSyncFetchHttpFailure(int status) {
    return 'Pull failed (HTTP $status); local data was not modified';
  }

  @override
  String get storageSyncRemoteTooLarge =>
      'The remote vault exceeds the 16 MiB limit';

  @override
  String storageSyncPropfindUnsupported(int status) {
    return 'The server does not support PROPFIND, which safe sync requires (HTTP $status); local and remote versions are kept';
  }

  @override
  String get storageSyncDirectoryCorrupt =>
      'The WebDAV directory response is damaged';

  @override
  String get storageSyncUnsafeVersionUrl =>
      'WebDAV returned an unsafe version address';

  @override
  String get storageSyncUnsafeVersionPath =>
      'WebDAV returned an unsafe version path';

  @override
  String get storageSyncUnknownObject =>
      'The sync directory contains an unknown object; stopped to preserve data';

  @override
  String get storageSyncCommittedMissing =>
      'A committed sync version is missing; stopped to prevent reverting to old data';

  @override
  String get storageSyncCommittedCorrupt =>
      'A committed sync version is damaged; stopped to prevent reverting to old data';

  @override
  String get storageSyncChainCorrupt =>
      'The sync version chain is damaged; all versions are kept';

  @override
  String storageSyncLockUnsupported(int status) {
    return 'The server does not support an exclusive WebDAV LOCK (HTTP $status); safe sync stopped';
  }

  @override
  String storageSyncUploadUnconfirmed(int status) {
    return 'The upload was not confirmed (HTTP $status); the old complete version is kept — pull again to verify';
  }

  @override
  String get storageSyncEtagInvalid =>
      'A valid strong ETag is missing; overwriting was refused';

  @override
  String storageSyncMkcolUnsupported(int status) {
    return 'The server does not support the version directory MKCOL (HTTP $status); remote data is kept';
  }

  @override
  String get storageSyncUploadVerificationFailed =>
      'Upload integrity verification failed; the old version is kept';

  @override
  String get storageSyncVersionCorrupt =>
      'The sync version content is damaged; local and remote versions are kept';

  @override
  String get storageSyncRemote => 'Remote';

  @override
  String storageSyncRemoteBranch(int index, int total, String id) {
    return 'Remote branch $index/$total ($id)';
  }

  @override
  String get storageSyncNoPendingBranch => 'There are no pending branches';

  @override
  String get storageSyncInProgress => 'Sync is already in progress';

  @override
  String get storageSyncLocalPasswordIncorrect =>
      'The local master password is incorrect';

  @override
  String get storageSyncKeyPinMissing =>
      'Local sync history is missing the data-key fingerprint; sync stopped to prevent replacement. Local and remote data are kept. Use “Migrate to a new sync address” to reinitialize';

  @override
  String get storageSyncRemoteMissing =>
      'The remote vault is missing; sync stopped and local data is kept. Check the address and the server backup';

  @override
  String get storageSyncKeyPinMismatch =>
      'The remote data key does not match local sync history; sync stopped. Local and remote data are kept. Check whether the server was replaced';

  @override
  String get storageSyncBranchKeyMismatch =>
      'A remote branch data key does not match this device; sync stopped. All branches and local data are kept';

  @override
  String get storageSyncPreviewStale => 'This sync preview is no longer valid';

  @override
  String get storageSyncStateChanged =>
      'The master password or sync history changed; generate a new preview';

  @override
  String get storageSyncLocalChanged =>
      'Local configuration changed; generate a new sync preview';

  @override
  String get storageSyncPendingBranches => 'Resolve all remote branches first';

  @override
  String get storageSyncCurrentPasswordIncorrect =>
      'The current master password is incorrect';

  @override
  String get storageSyncRemoteMissingPassword =>
      'The remote vault is missing; the master password was not changed';

  @override
  String get storageSyncKeyPinUnbound =>
      'The sync address is not yet bound to a data-key fingerprint by a sync preview; complete a sync preview before changing the master password';

  @override
  String get storageSyncBranchesPending =>
      'The remote has multiple preserved branches; resolve sync conflicts before changing the master password';

  @override
  String get storageSyncKeyPinMismatchPassword =>
      'The remote data key does not match local sync history; the master password was not changed. Local and remote data are kept';

  @override
  String get storageSyncKeyChanged =>
      'The data key changed during rotation; nothing was uploaded and the master password was not changed';

  @override
  String get storageSyncPasswordChanged =>
      'The master password changed; verify again';

  @override
  String get storageSyncLocalSaveFailed =>
      'Saving the local master password did not complete; if the remote was updated, recover by syncing with the old local password and the new remote password';

  @override
  String get repoAuthorityExpired => 'The authorization context has expired';

  @override
  String get repoSyncBusy =>
      'A sync, restore, or master password change is in progress';

  @override
  String get repoVaultKeyMissing =>
      'The decryption key is missing from system secure storage; the existing vault has been preserved';

  @override
  String get repoWrongMasterPassword =>
      'The current master password is incorrect';

  @override
  String get repoMasterPasswordChanged =>
      'The master password has changed; authenticate again';

  @override
  String get repoProtectionChanged =>
      'Protection settings or the master password have changed; authenticate again';

  @override
  String get repoInvalidProfileName =>
      'The profile name must contain 1–100 characters and no control characters';

  @override
  String get repoSerialProfileLimit => 'You can save up to 100 serial profiles';

  @override
  String get repoTooManySyncEntries => 'Too many sync entries';

  @override
  String get repoHostIdentityMismatch => 'The host identity does not match';

  @override
  String get repoUnknownSyncEntry =>
      'Unknown sync entry; local data will not be overwritten';

  @override
  String get repoMissingJumpHost =>
      'A synced host references a missing jump host; retain that jump host or edit the host';

  @override
  String get repoInvalidSyncFingerprint =>
      'The sync data key fingerprint has an invalid format';

  @override
  String get repoSyncIdentityMismatch =>
      'The sync address and data key fingerprint do not match';

  @override
  String get repoSyncPreviewOutdated =>
      'Local settings have changed; generate a new sync preview';

  @override
  String get repoMissingBackup => 'The selected backup does not exist';

  @override
  String get repoRestorePreviewOutdated =>
      'Local data, backups, or the master password have changed; preview again';

  @override
  String get filesKeyboardShortcutsTitle => 'File shortcuts';

  @override
  String get filesKeyboardShortcutsBody =>
      'Ctrl+L  Go to the current pane\'s folder\nCtrl+F  Filter the current pane\nF5 / Ctrl+R  Refresh the current pane\nAlt+← / →  Back / forward\nAlt+↑  Parent folder\nEnter  Open focused item\nEsc  Clear filter, again returns to the file area\n\nThese apply only inside the file page; text fields keep their normal editing shortcuts.';

  @override
  String get filesClose => 'Close';

  @override
  String get filesSessionUnavailable => 'File session is unavailable';

  @override
  String get filesLinkNotOpenable =>
      'Symbolic links and special files cannot be opened';

  @override
  String get filesGoToDirectoryTitle => 'Go to directory';

  @override
  String get filesGoToLocalTitle => 'Go to local folder';

  @override
  String get filesFilterRemoteTitle => 'Filter current folder';

  @override
  String get filesFilterLocalTitle => 'Filter local folder';

  @override
  String get filesOperationFailed =>
      'Operation failed. Check permissions, the name, or the connection.';

  @override
  String get filesConflictTitle => 'Target file already exists';

  @override
  String filesConflictBody(String name) {
    return '$name\nThe existing file will be kept.';
  }

  @override
  String get filesSkip => 'Skip';

  @override
  String get filesKeepBoth => 'Keep both';

  @override
  String get filesLocalTab => 'Local';

  @override
  String get filesRemoteTab => 'Remote';

  @override
  String get filesLocalPaneTitle => 'Local files';

  @override
  String get filesRemotePaneTitle => 'Remote files';

  @override
  String get filesChooseLocalFolder => 'Choose local folder';

  @override
  String get filesCopyLocalPath => 'Copy local path';

  @override
  String get filesGoToLocalDirectory => 'Go to local directory';

  @override
  String get filesBack => 'Back';

  @override
  String get filesForward => 'Forward';

  @override
  String get filesParent => 'Parent folder';

  @override
  String get filesRefreshLocal => 'Refresh local folder';

  @override
  String get filesUploadSelected => 'Upload selected';

  @override
  String get filesFilter => 'Filter';

  @override
  String get filesLocalBrowserOptions => 'Local browse options';

  @override
  String get filesChooseFolder => 'Choose folder';

  @override
  String get filesInitialDirectory => 'Initial directory';

  @override
  String get filesSortName => 'Sort by name';

  @override
  String get filesSortSize => 'Sort by size';

  @override
  String get filesSortModified => 'Sort by modified time';

  @override
  String get filesSortDescending => 'Descending';

  @override
  String get filesShowHidden => 'Show hidden files';

  @override
  String get filesSelectAllFiles => 'Select all files';

  @override
  String get filesClearSelection => 'Clear selection';

  @override
  String get filesSwitchToRemote => 'Switch to remote files';

  @override
  String get filesSwitchToLocal => 'Switch to local files';

  @override
  String get filesKeyboardShortcuts => 'Keyboard shortcuts';

  @override
  String get filesNoLocalHome =>
      'Could not determine the system home folder. Choose a local folder to start browsing.';

  @override
  String get filesNoMatches => 'No matching files';

  @override
  String get filesShowHiddenHint => 'Show hidden files in browse options.';

  @override
  String get filesTryOtherName => 'Try another name or clear the filter.';

  @override
  String get filesLocalReadFailed => 'Could not read local folder';

  @override
  String get filesReadingLocal => 'Reading local folder…';

  @override
  String get filesLocalListHint =>
      'The folder list appears when reading finishes.';

  @override
  String get filesFolderEmpty => 'This folder is empty';

  @override
  String get filesLocalEmptyHint => 'Local files appear here.';

  @override
  String get filesClearLocalFilter => 'Clear local filter';

  @override
  String filesItemsCount(int visible, int total) {
    return '$visible / $total items';
  }

  @override
  String filesSelectedSuffix(int count) {
    return ' · $count selected';
  }

  @override
  String get filesViewLocalError => 'View local folder error';

  @override
  String get filesLocalFileActions => 'Local file actions';

  @override
  String get filesOpen => 'Open';

  @override
  String get filesUpload => 'Upload';

  @override
  String get filesRefresh => 'Refresh';

  @override
  String get filesNewDirectory => 'New folder';

  @override
  String get filesUploadFiles => 'Upload files';

  @override
  String get filesDownloadSelected => 'Download selected';

  @override
  String get filesFilterFiles => 'Filter files';

  @override
  String get filesBrowseOptions => 'Browse options';

  @override
  String get filesSelectAllDownloadable => 'Select all downloadable files';

  @override
  String get filesReconnectingHint =>
      'Reconnecting; the list refreshes once connected.';

  @override
  String get filesDirectoryReadFailed => 'Could not read folder';

  @override
  String get filesReconnectingShort => 'Reconnecting…';

  @override
  String get filesCannotReadDirectory => 'Cannot read folder';

  @override
  String get filesReconnectSession => 'Reconnect file session';

  @override
  String get filesReconnecting => 'Reconnecting…';

  @override
  String get filesReconnect => 'Reconnect';

  @override
  String get filesViewDirectoryError => 'View folder error';

  @override
  String get filesReadingDirectory => 'Reading folder…';

  @override
  String get filesReadingWait => 'Please wait; the folder list appears here.';

  @override
  String get filesConnectToBrowse => 'Connect to browse remote files.';

  @override
  String get filesDirectoryEmpty => 'This folder is empty';

  @override
  String get filesRemoteEmptyHint =>
      'Upload files or create a folder to see them here.';

  @override
  String get filesFilterCurrent => 'Filter current folder';

  @override
  String get filesClearFilter => 'Clear filter';

  @override
  String get filesDirectoryType => 'Folder';

  @override
  String get filesSymlinkType => 'Symbolic link';

  @override
  String get filesFileType => 'File';

  @override
  String get filesOtherType => 'Other';

  @override
  String get filesFileActions => 'File actions';

  @override
  String get filesRename => 'Rename';

  @override
  String get filesDelete => 'Delete';

  @override
  String get filesDeleteConfirmTitle => 'Delete remote item?';

  @override
  String get filesDownload => 'Download';

  @override
  String get filesClearCompleted => 'Clear completed';

  @override
  String get filesOpenQueue => 'Open transfer queue';

  @override
  String get filesExpandQueue => 'Expand transfer queue';

  @override
  String get filesCollapseQueue => 'Collapse transfer queue';

  @override
  String get filesCloseQueue => 'Close transfer queue';

  @override
  String get filesTransferQueue => 'Transfer queue';

  @override
  String get filesUnknown => 'Unknown';

  @override
  String get filesViewFailureReason => 'View failure reason';

  @override
  String get filesTransferIncomplete => 'Transfer incomplete';

  @override
  String get filesRetryHint =>
      'Check the connection and file permissions, then retry.';

  @override
  String get filesRetry => 'Retry';

  @override
  String get filesCancelAction => 'Cancel';

  @override
  String get filesStateQueued => 'Queued';

  @override
  String get filesStateRunning => 'Transferring';

  @override
  String get filesStateComplete => 'Complete';

  @override
  String get filesStateCancelled => 'Cancelled';

  @override
  String get filesStateFailed => 'Failed, retryable';

  @override
  String filesTransferProgress(String state, String current, String total) {
    return '$state · $current / $total';
  }

  @override
  String filesTransferFailureDetail(String name, String reason) {
    return '$name\n\n$reason';
  }

  @override
  String get filesCopyRemotePath => 'Copy remote path';

  @override
  String get filesGoToRemoteDirectory => 'Go to directory';

  @override
  String get filesUnknownSize => 'Unknown size';

  @override
  String get filesErrorInvalidRemoteName => 'Invalid remote file name';

  @override
  String get filesErrorConnectionContextExpired =>
      'File connection context expired';

  @override
  String get filesErrorOperationContextExpired =>
      'File operation context expired';

  @override
  String get filesErrorOperationContextChanged =>
      'File operation context changed; select again';

  @override
  String get filesErrorConnectionClosed => 'File connection has ended';

  @override
  String get filesErrorHostConfigChanged =>
      'Host connection settings changed. Reopen file transfer from the host overview.';

  @override
  String get filesErrorConnectFailed =>
      'SFTP connection failed. Check the network, credentials, and host key, then retry.';

  @override
  String get filesErrorDisconnected =>
      'Connection closed before the list refreshed. Reconnect to browse again; unfinished transfers need a manual retry.';

  @override
  String get filesErrorInterrupted =>
      'The connection was interrupted, so the transfer result is unconfirmed. Check the target file before retrying.';

  @override
  String get filesErrorSessionUnavailable => 'File session is unavailable';

  @override
  String get filesErrorNeedReload => 'Reload the directory first';

  @override
  String get filesErrorInvalidRemotePath => 'Enter a valid remote path';

  @override
  String filesErrorDirectoryTooLarge(int max) {
    return 'The directory exceeds the $max-item limit. Open a smaller subfolder.';
  }

  @override
  String filesErrorReadDirectory(int max) {
    return 'Could not read the target directory. Check the path and permissions ($max-item limit). The current list was preserved.';
  }

  @override
  String get filesErrorPreviewSymlink =>
      'Preview does not follow symbolic links';

  @override
  String get filesErrorPreviewLimit => 'Preview is limited to 1 MiB';

  @override
  String get filesErrorQueueFull => 'Transfer queue is full';

  @override
  String get filesErrorCannotRetry => 'This task cannot be retried';

  @override
  String get filesErrorDownloadSymlink =>
      'Downloads do not follow symbolic links';

  @override
  String get filesErrorUploadChanged =>
      'The local source file changed size after it was selected; upload cancelled.';

  @override
  String get filesTransferLocalIo =>
      'Could not read or write local files. Check the destination, permissions, or free space. Existing target files were not overwritten.';

  @override
  String get filesTransferMissing =>
      'The remote file or folder does not exist. Refresh the folder and retry.';

  @override
  String get filesTransferAccess =>
      'The remote side denied access. Check file and folder permissions.';

  @override
  String get filesTransferTimeout =>
      'The transfer timed out. Check the connection and retry.';

  @override
  String get filesTransferGeneric =>
      'The transfer did not finish. Check the connection and file permissions, then retry. Existing target files were not overwritten.';

  @override
  String get filesStatusConnecting => 'Connecting';

  @override
  String get filesStatusReconnecting => 'Reconnecting';

  @override
  String get filesStatusConnected => 'Connected';

  @override
  String get filesStatusConnectFailed => 'Connection failed';

  @override
  String get filesStatusDisconnected => 'Disconnected';

  @override
  String get filesStatusClosed => 'Closed';

  @override
  String get filesLocalErrorInvalidPath => 'Enter a valid local folder';

  @override
  String get filesLocalErrorHome =>
      'Could not determine the system home folder';

  @override
  String get filesLocalErrorAbsolute =>
      'Enter an absolute path or choose a local folder first';

  @override
  String get filesLocalErrorUnavailable => 'Local file browsing is unavailable';

  @override
  String get filesLocalErrorSymlink => 'Symbolic-link folders are not followed';

  @override
  String get filesLocalErrorNotFolder =>
      'The local folder does not exist or is unreadable';

  @override
  String filesLocalLimit(int count) {
    return 'The local folder reached the $count-item limit; showing the first $count items';
  }

  @override
  String get filesLocalErrorRead =>
      'Could not read the local folder. Check the path and permissions. The current folder was preserved.';

  @override
  String get filesLocalErrorStale =>
      'The local file operation is no longer valid';

  @override
  String get filesLocalErrorSourceChanged =>
      'The local source file disappeared, was replaced, or is not a regular file. Upload cancelled.';

  @override
  String get filesLocalTypeFolder => 'Folder';

  @override
  String get filesLocalTypeFile => 'File';

  @override
  String get filesLocalTypeLink => 'Link';

  @override
  String get filesLocalTypeOther => 'Other';

  @override
  String get themeSectionGeneral => 'General';

  @override
  String get themeSectionMcp => 'MCP';

  @override
  String get themeSectionAppearance => 'Appearance';

  @override
  String get themeSectionTerminal => 'Terminal';

  @override
  String get themeSectionShortcuts => 'Shortcuts';

  @override
  String get themeSectionSecurity => 'Security';

  @override
  String get themeSectionSync => 'Sync';

  @override
  String get themeSettingsTitle => 'Settings';

  @override
  String get themeBackToCategories => 'Back to setting categories';

  @override
  String get themeSearchHint => 'Search settings';

  @override
  String get themeSettingsCategory => 'Setting category';

  @override
  String get themeClose => 'Close';

  @override
  String get themeLanguageTitle => 'Language';

  @override
  String get themeLanguageDescription =>
      'Follow the system language or use Chinese or English.';

  @override
  String get themeLanguageSystem => 'System';

  @override
  String get themeLanguageChinese => '中文';

  @override
  String get themeLanguageEnglish => 'English';

  @override
  String get themeSearchAppearance =>
      'appearance theme color presets interface font size background image URL status bar detailed hints local terminal serial language';

  @override
  String get themeSearchTerminal =>
      'terminal font size output highlighting shortcuts';

  @override
  String get themeSearchShortcuts =>
      'shortcuts keyboard hotkeys keys terminal files workspace library command palette copy paste search refresh navigation';

  @override
  String get themeSearchSecurity =>
      'security master password lock sensitive actions host identity verification';

  @override
  String get themeSearchSync => 'sync WebDAV backup';

  @override
  String get themeSearchMcp =>
      'MCP service client agent listen approval keys screen lock';

  @override
  String get themeSearchGeneral =>
      'general close window system tray repeated launch duplicate instance about version license';

  @override
  String get themeStatusSyncLocal =>
      'Connection settings are stored only on this device';

  @override
  String get themeStatusSaveFailed =>
      'Not saved; the previous value was restored';

  @override
  String get themeStatusSaving => 'Saving…';

  @override
  String get themeStatusDirty => 'Not saved yet';

  @override
  String get themeStatusSaved => 'Saved on this device';

  @override
  String get themeFontDraftTitle => 'Font names are not saved yet';

  @override
  String get themeFontDraftMessage =>
      'Saved settings are kept. What should happen to the font names that are not submitted?';

  @override
  String get themeContinueEditing => 'Keep editing';

  @override
  String get themeDiscardDraft => 'Discard unsaved changes';

  @override
  String get themeSaveAndClose => 'Save and close';

  @override
  String themeUiFontFallback(String family) {
    return 'Interface font “$family”: the system may not resolve it. If unavailable, the system interface font is used.';
  }

  @override
  String themeTerminalFontFallback(String family) {
    return 'Terminal font “$family”: the system may not resolve it. If unavailable, the system monospace font is used.';
  }

  @override
  String get themeVerifyMasterPassword => 'Verify current master password';

  @override
  String get themeMasterPasswordIncorrect => 'Master password is incorrect';

  @override
  String get themeSetMasterPasswordPrompt =>
      'Set a master password (at least 8 characters)';

  @override
  String get themeConfirmMasterPassword => 'Enter the master password again';

  @override
  String get themeMasterPasswordMismatch => 'The passwords do not match';

  @override
  String get themeMasterPasswordSetupFailed =>
      'Master password setup did not finish. Check the password length and sync status.';

  @override
  String get themeVerifyMasterPasswordToChangeStartup =>
      'Verify the master password to change startup protection';

  @override
  String get themeStartupProtectionFailed =>
      'Startup protection was not changed. Check the master password or reopen settings.';

  @override
  String get themeResetAppearanceTitle => 'Reset appearance and terminal?';

  @override
  String get themeResetAppearanceMessage =>
      'Only the theme preset, interface font, and terminal font and size are reset. Security, sync, hosts, and credentials are unchanged.';

  @override
  String get themeResetAppearanceButton => 'Reset appearance and terminal';

  @override
  String get themeCloseWindowTitle => 'Closing the window';

  @override
  String get themeCloseWindowDescription =>
      'Desktop only. When enabled and the system tray is available, closing the window hides it to the tray and MCP keeps running.';

  @override
  String get themeKeepInTray => 'Keep running in the system tray after closing';

  @override
  String get themeKeepInTrayOn =>
      'Closing only hides the window. Choose Quit from the tray menu to end the app.';

  @override
  String get themeKeepInTrayOff => 'Closing the window exits the app.';

  @override
  String get themeTraySettingsFailed =>
      'Tray setting was not saved; the previous value was restored';

  @override
  String get themeStartupTitle => 'Start at login';

  @override
  String get themeStartupDescription =>
      'Desktop only. Start salp automatically after you sign in.';

  @override
  String get themeLaunchOnStartup => 'Start salp when I sign in';

  @override
  String get themeLaunchOnStartupOn =>
      'A startup entry exists for the current user.';

  @override
  String get themeLaunchOnStartupOff => 'salp does not start with the system.';

  @override
  String get themeSilentStartup => 'Start silently';

  @override
  String get themeSilentStartupOn =>
      'Start hidden in the system tray; use the tray menu to show the window again.';

  @override
  String get themeSilentStartupOff => 'Show the main window on startup.';

  @override
  String get themeSilentStartupRequires =>
      'Enable “Start salp when I sign in” first.';

  @override
  String get themeStartupSettingsFailed =>
      'Startup setting was not saved; the previous value was restored';

  @override
  String get themeDuplicateLaunchTitle => 'Repeated launches';

  @override
  String get themeDuplicateLaunchDescription =>
      'Launching salp again does not start a second process; the existing instance handles the request.';

  @override
  String get themeDuplicateLaunchRemember => 'Remember my choice next time';

  @override
  String get themeDuplicateLaunchRememberOn =>
      'Launching while hidden in the tray performs the action chosen in the previous prompt.';

  @override
  String get themeDuplicateLaunchRememberOff =>
      'Launching while hidden in the tray shows the prompt.';

  @override
  String get themeDuplicateLaunchSettingsFailed =>
      'Repeated-launch setting was not saved; the previous value was restored';

  @override
  String get themeAboutTitle => 'About salp';

  @override
  String get themeAboutDescription =>
      'Cross-platform SSH and remote access workbench';

  @override
  String get themeVersion => 'Version';

  @override
  String get themeOpenSourceLicense => 'Open-source license';

  @override
  String get themeThirdPartyLicenses => 'Third-party licenses';

  @override
  String get themeMonospaceFontName => 'Monospace font name';

  @override
  String get themeUiFontName => 'Interface font name';

  @override
  String get themeFontHint => 'System default · choose a system font';

  @override
  String get themeChooseSystemFont => 'Choose system font';

  @override
  String get themeSaveFont => 'Save font';

  @override
  String get themeColorPresets => 'Color presets';

  @override
  String get themeColorPresetsDescription =>
      'Appearance preferences are stored only on this device.';

  @override
  String get themeMode => 'Interface theme';

  @override
  String get themeModeDescription =>
      'Changes the app interface. Terminals keep the selected palette.';

  @override
  String get themeModeLight => 'Light';

  @override
  String get themeModeDark => 'Dark';

  @override
  String get themeModeSystem => 'System';

  @override
  String get themePresetCarbonOrange => 'Carbon orange';

  @override
  String get themePresetGraphiteTeal => 'Graphite teal';

  @override
  String get themePresetTermiusBlueGray => 'Termius blue gray';

  @override
  String get themePresetNocturneAmber => 'Nocturne amber';

  @override
  String get themePresetSlateAzure => 'Slate azure';

  @override
  String get themeInterfaceText => 'Interface text';

  @override
  String get themeInterfaceFont => 'Interface font';

  @override
  String get themeInterfaceFontDescription =>
      'Choose a system font and preview it, or enter an existing font name.';

  @override
  String get themeInterfaceFontSize => 'Interface font size';

  @override
  String get themeUiFontPreview =>
      'Connect your workspace The quick brown fox jumps over the lazy dog 我可以吞下玻璃而不伤身体 Aa 0123456789';

  @override
  String get themeStatusBar => 'Status bar';

  @override
  String get themeStatusBarDescription =>
      'Controls how much information the workbench status bar shows.';

  @override
  String get themeShowStatusBarHints => 'Show detailed hints';

  @override
  String get themeShowStatusBarHintsDescription =>
      'Shows resource probe metrics, retry and host or script counts, and labels the local terminal and serial entries.';

  @override
  String get themeTerminalText => 'Terminal text';

  @override
  String get themeTerminalTextDescription =>
      'Independent from interface text and applied to terminals and the preview.';

  @override
  String get themeTerminalFont => 'Terminal font';

  @override
  String get themeTerminalFontDescription =>
      'A monospaced font is recommended.';

  @override
  String get themeTerminalFontSize => 'Terminal font size';

  @override
  String get themeOutputHighlighting => 'Output highlighting';

  @override
  String get themeTerminalRuleHighlighting => 'Terminal rule highlighting';

  @override
  String get themeTerminalRuleHighlightingDescription =>
      'Literal or regular expression · ANSI colors take priority';

  @override
  String get themeEditHighlightRules => 'Edit highlighting rules';

  @override
  String get themeTerminalSettings => 'Terminal settings';

  @override
  String get themeTerminalSettingsDescription =>
      'Keep terminal input and reconnect behavior close to the active shell.';

  @override
  String get themeAutocomplete => 'Autocomplete (beta)';

  @override
  String get themeAutocompleteDescription =>
      'Show imported local shell-history commands on demand. Selecting one inserts text only; it never runs a command.';

  @override
  String get themeAutocompleteDisabled => 'Disabled';

  @override
  String get themeAutocompleteShellHistory => 'Shell history';

  @override
  String get themeAutoreconnect => 'Autoreconnect';

  @override
  String get themeAutoreconnectDescription =>
      'Retry SSH and Mosh sessions with bounded backoff after an unexpected disconnect.';

  @override
  String get themeImportShellHistory => 'Import shell history';

  @override
  String get themeImportShellHistoryDescription =>
      'Store a bounded, encrypted local copy of a user-selected Bash or Zsh history file.';

  @override
  String get themeImportShellHistoryButton => 'Choose history file';

  @override
  String get themeImportShellHistoryEmpty =>
      'No usable commands were found in that file.';

  @override
  String get themeImportShellHistoryFailed =>
      'Shell history could not be imported.';

  @override
  String get themeCopyOnSelect => 'Select text to copy';

  @override
  String get themeCopyOnSelectDescription =>
      'Copy a terminal selection immediately when it is completed.';

  @override
  String get themeRightClickPaste => 'Right click to paste';

  @override
  String get themeRightClickPasteDescription =>
      'Paste clipboard text directly on a terminal right click.';

  @override
  String get themeBellSound => 'Bell sound';

  @override
  String get themeBellSoundDescription =>
      'Play the platform alert sound when the shell rings the terminal bell.';

  @override
  String get themeBrightBold => 'Use bright colours for bold text';

  @override
  String get themeBrightBoldDescription =>
      'Render ANSI bold colours with the bright variant.';

  @override
  String get themeTerminalEmulation => 'Terminal emulation type';

  @override
  String get themeTerminalEmulationDescription =>
      'Advertise this terminal type to SSH PTY sessions.';

  @override
  String get themeAutocompleteShortcut => 'Ctrl + Space';

  @override
  String get themeAutocompleteTitle => 'Shell history suggestions';

  @override
  String get themeAutocompleteSearchHint => 'Filter commands';

  @override
  String get themeAutocompleteInsert => 'Insert';

  @override
  String get themeAutocompleteNoHistory =>
      'Import shell history to see suggestions.';

  @override
  String get themeImportShellHistoryDone => 'Shell history imported.';

  @override
  String get themeShortcutPageDescription =>
      'Search actions, keys, and the surface where each shortcut is active. Text fields and terminals keep their own input rules.';

  @override
  String get themeShortcutSearchHint => 'Search shortcuts';

  @override
  String get themeShortcutClearSearch => 'Clear shortcut search';

  @override
  String get themeShortcutPlatform => 'Platform';

  @override
  String get themeShortcutPlatformAll => 'All platforms';

  @override
  String get themeShortcutPlatformPc => 'PC';

  @override
  String get themeShortcutPlatformApple => 'macOS / iOS';

  @override
  String get themeShortcutScope => 'Active in';

  @override
  String get themeShortcutScopeAll => 'All surfaces';

  @override
  String get themeShortcutScopeWorkspace => 'Workspace';

  @override
  String get themeShortcutScopeTerminal => 'Terminal';

  @override
  String get themeShortcutScopeFiles => 'Files';

  @override
  String get themeShortcutScopeLibrary => 'Hosts';

  @override
  String get themeShortcutScopePalette => 'Command palette';

  @override
  String get themeShortcutGroupWorkspace => 'Workspace';

  @override
  String get themeShortcutGroupTerminal => 'Terminal';

  @override
  String get themeShortcutGroupFiles => 'Files';

  @override
  String get themeShortcutGroupLibrary => 'Hosts';

  @override
  String get themeShortcutGroupPalette => 'Command palette';

  @override
  String get themeShortcutActionQuickSwitch =>
      'Open quick switch outside a terminal';

  @override
  String get themeShortcutActionQuickSwitchGlobal =>
      'Open quick switch from any workspace surface';

  @override
  String get themeShortcutActionTabs => 'Move to the previous or next tab';

  @override
  String get themeShortcutActionCopy => 'Copy terminal selection';

  @override
  String get themeShortcutActionPaste => 'Paste into the terminal';

  @override
  String get themeShortcutActionSelectAll => 'Select all terminal output';

  @override
  String get themeShortcutActionPasteInsert => 'Paste into the terminal';

  @override
  String get themeShortcutActionSearch => 'Open terminal output search';

  @override
  String get themeShortcutActionSearchNext => 'Move to the next terminal match';

  @override
  String get themeShortcutActionSearchPrevious =>
      'Move to the previous terminal match';

  @override
  String get themeShortcutActionSearchClose => 'Close terminal search';

  @override
  String get themeShortcutActionFilesFilter => 'Filter the current file pane';

  @override
  String get themeShortcutActionFilesGoTo =>
      'Go to the current file pane\'s folder';

  @override
  String get themeShortcutActionFilesRefresh => 'Refresh the current file pane';

  @override
  String get themeShortcutActionFilesBack => 'Go back in the file pane';

  @override
  String get themeShortcutActionFilesForward => 'Go forward in the file pane';

  @override
  String get themeShortcutActionFilesParent => 'Open the parent folder';

  @override
  String get themeShortcutActionFilesOpen => 'Open the focused file or folder';

  @override
  String get themeShortcutActionFilesClear =>
      'Clear the file filter or leave the file pane';

  @override
  String get themeShortcutActionLibraryOpen => 'Open the focused host';

  @override
  String get themeShortcutActionLibrarySelect => 'Select the focused host';

  @override
  String get themeShortcutActionPaletteMove =>
      'Move through command palette results';

  @override
  String get themeShortcutActionPaletteAccept =>
      'Open the selected command palette result';

  @override
  String get themeShortcutActionPaletteClose => 'Close the command palette';

  @override
  String get themeShortcutNoMatches => 'No shortcuts match this search';

  @override
  String get themeCommonShortcuts => 'Common shortcuts';

  @override
  String get themeCommonShortcutsDescription =>
      'Find searches only the current terminal output. Ctrl+C, Ctrl+D, and other terminal keys still go to the remote side.';

  @override
  String get themeShortcutQuickSwitch => 'Quickly switch host or session';

  @override
  String get themeShortcutFindTerminal => 'Find terminal output';

  @override
  String get themeShortcutPreviousNextTab => 'Previous or next tab';

  @override
  String get themeShortcutPreviousNextMatch => 'Previous or next match';

  @override
  String get themeShortcutCloseFind => 'Close find and return to the terminal';

  @override
  String get themeMasterPassword => 'Master password';

  @override
  String get themeMasterPasswordDescription =>
      'Local data is always encrypted. The master password protects app locking, sensitive action verification, and encrypted sync.';

  @override
  String get themeMasterPasswordIsSet => 'Master password is set';

  @override
  String get themeMasterPasswordNotSet => 'No master password is set';

  @override
  String get themeChangeMasterPassword => 'Change master password';

  @override
  String get themeSetMasterPassword => 'Set master password';

  @override
  String get themeSessionLock => 'Session lock';

  @override
  String get themeSessionLockWithMaster =>
      'Manual and idle locking unlock with the master password. Operating system lock protection always remains.';

  @override
  String get themeSessionLockWithoutMaster =>
      'Set a master password before using manual or idle app locking. Operating system lock protection still applies.';

  @override
  String get themeVerifyMasterAtStartup =>
      'Ask for the master password at startup';

  @override
  String get themeVerifyMasterAtStartupDescription =>
      'When off, the system key store opens the app automatically.';

  @override
  String get themeAutoLockAfterIdle => 'Lock after idle';

  @override
  String get themeAutoLockOff => 'Off';

  @override
  String themeAutoLockMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get themeAutoLockFailed => 'Auto-lock setting was not saved';

  @override
  String get themeSensitiveReauth => 'Re-authentication for sensitive actions';

  @override
  String get themeSensitiveReauthDescription =>
      'Modify credentials and host trust, reveal sensitive content, view local logs, and configure MCP permissions.';

  @override
  String get themeVerifyByCategory => 'Require verification by category';

  @override
  String get themeVerifyByCategoryWithMaster =>
      'Changes require the current master password.';

  @override
  String get themeVerifyByCategoryWithoutMaster =>
      'Set a master password first.';

  @override
  String get themeConfigureSensitiveActions => 'Configure sensitive actions';

  @override
  String get themeHostKeyVerification => 'SSH host identity verification';

  @override
  String get themeHostKeyVerificationDescription =>
      'The first connection requires checking and saving the host key. A changed key blocks the connection until it is confirmed and saved again.';

  @override
  String themeDecreaseSize(String label) {
    return 'Decrease $label';
  }

  @override
  String themeIncreaseSize(String label) {
    return 'Increase $label';
  }

  @override
  String get themeMcpUnavailableAndroid =>
      'MCP service is not available on Android yet';

  @override
  String get themeMcpServiceAndClients => 'MCP service and clients';

  @override
  String get themeManageMcp => 'Manage MCP service and clients';

  @override
  String get toolsAuthSshAgent => 'SSH Agent';

  @override
  String get toolsAuthPrivateKeyPassphrase =>
      'Private key · passphrase configured';

  @override
  String get toolsAuthPrivateKey => 'Private key';

  @override
  String get toolsKeysTitle => 'Key management';

  @override
  String get toolsKeysSubtitle =>
      'Key-auth hosts · authentication metadata only';

  @override
  String get toolsKeysDescription =>
      'Review each host\'s authentication method; editing still opens the existing host editor.';

  @override
  String toolsKeysHostCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hosts',
      one: '1 host',
    );
    return '$_temp0';
  }

  @override
  String get toolsUngrouped => 'Ungrouped';

  @override
  String get toolsMetadataTitle => 'Authentication metadata only';

  @override
  String get toolsKeysMetadataBody =>
      'Private keys, passphrases and fingerprints are never shown here; this is not a separate key store and offers no key CRUD.';

  @override
  String get toolsEdit => 'Edit';

  @override
  String toolsEditHost(String name) {
    return 'Edit $name';
  }

  @override
  String get toolsKeysEmptyTitle => 'No key-auth hosts yet';

  @override
  String get toolsKeysEmptyBody =>
      'Choose SSH Agent or import a private key in the host editor; the host label, address and authentication method will then appear here.';

  @override
  String get toolsKeysEmptyFootnote =>
      'Metadata only; private keys, passphrases and fingerprints are never shown.';

  @override
  String get toolsKeysNoMatchTitle => 'No matching key hosts';

  @override
  String toolsKeysNoMatchBody(String query) {
    return '“$query” does not match a host label, address, username or group.';
  }

  @override
  String get toolsScriptsSelectToDelete => 'Select a script to delete.';

  @override
  String get toolsScriptsInvalidName =>
      'Enter a name; scripts may not exceed 64 KiB.';

  @override
  String get toolsScriptsDeleted => 'Script deleted';

  @override
  String get toolsScriptsSaved => 'Script saved';

  @override
  String get toolsScriptsSaveFailed =>
      'The operation did not complete; check the content or reopen script management.';

  @override
  String get toolsScriptsSelectTarget => 'Select a connected terminal session.';

  @override
  String get toolsScriptsTargetUnavailable =>
      'The selected session is disconnected or locked.';

  @override
  String get toolsScriptsPasted =>
      'Pasted the current preview; no Enter is appended.';

  @override
  String get toolsScriptsContent => 'Script content';

  @override
  String toolsScriptsSelected(String name) {
    return 'Selected · $name';
  }

  @override
  String get toolsScriptsSearch => 'Search scripts';

  @override
  String get toolsScriptsNoMatches => 'No matching scripts.';

  @override
  String get toolsScriptsNameLabel => 'Group / name';

  @override
  String get toolsScriptsNameHint => 'maintenance / check disk';

  @override
  String get toolsScriptsPreviewLabel => 'Script preview (edit before sending)';

  @override
  String get toolsScriptsPreviewNote =>
      'Paste sends only the current preview; if it contains newlines the remote may execute immediately. No Enter is appended.';

  @override
  String get toolsScriptsSave => 'Save script';

  @override
  String get toolsScriptsDelete => 'Delete script';

  @override
  String get toolsScriptsPaste => 'Paste to selected session';

  @override
  String get toolsScriptsClear => 'Clear form';

  @override
  String get toolsScriptsTargetTitle => 'Paste target';

  @override
  String get toolsScriptsTargetNote =>
      'Select one connected terminal explicitly; nothing is broadcast to other sessions.';

  @override
  String get toolsScriptsTargetLabel => 'Paste target (connected terminal)';

  @override
  String toolsScriptsTargetDisconnected(String label) {
    return '$label (disconnected)';
  }

  @override
  String get toolsScriptsNoTarget => 'No paste target selected.';

  @override
  String get toolsScriptsDanger =>
      'Risk boundary: content with newlines may still execute immediately on the remote. Paste sends only the current preview and never appends Enter.';

  @override
  String get toolsScriptsTitle => 'Script management';

  @override
  String get toolsScriptsDescription =>
      'Save reusable commands and paste them into one selected terminal.';

  @override
  String get scriptNew => 'New script';

  @override
  String get scriptEdit => 'Edit script';

  @override
  String get scriptDiscard => 'Discard unsaved script?';

  @override
  String get scriptDiscardNote =>
      'Your changes have not been saved. Cancel to keep editing, or confirm to discard them.';

  @override
  String scriptDeleteNote(String name) {
    return 'Delete $name? Only this saved script is removed; connected terminals are unchanged.';
  }

  @override
  String get scriptNameExists =>
      'This name already exists. Choose another name.';

  @override
  String get scriptChanged =>
      'This script changed or was deleted. Reopen it before saving.';

  @override
  String toolsScriptsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scripts',
      one: '1 script',
    );
    return '$_temp0';
  }

  @override
  String get toolsLogsListFailed => 'Failed to read the log list.';

  @override
  String get toolsLogsReadFailed =>
      'The log cannot be read, is still being written, or authorization expired.';

  @override
  String get toolsLogsDeleteTitle => 'Delete this log?';

  @override
  String get toolsLogsDeleteBody =>
      'This only deletes the selected local log; other records are untouched.';

  @override
  String get toolsLogsDeleteFailed => 'Delete failed';

  @override
  String get toolsLogsSaveFailed => 'Could not save the log bookmark';

  @override
  String get toolsLogsExportFailed => 'Could not export the log';

  @override
  String get toolsLogsCommentFailed =>
      'Could not save the comment. Your text is kept; try again.';

  @override
  String get toolsLogsCommentTooLong =>
      'Comments can contain up to 2000 characters.';

  @override
  String get toolsLogsCommentLimit =>
      'The local comment limit has been reached. Remove comments you no longer need.';

  @override
  String get toolsLogsBack => 'Back to list';

  @override
  String get toolsAuditDescription =>
      'Call metadata only: no commands, file paths, output or keys. Encrypted locally and retained for 7 days. A started record without a result means the outcome is unknown.';

  @override
  String toolsLogsDescription(String policy) {
    return 'New connections are recorded automatically by default; turn this off in Log settings. Existing logs may contain raw secrets. Current policy: $policy';
  }

  @override
  String get toolsLogsSettings => 'Log settings';

  @override
  String get toolsLogsCompactEnabled =>
      'New connections are recorded automatically. Logs may contain secrets.';

  @override
  String get toolsLogsCompactDisabled =>
      'Automatic recording is off. Existing logs may contain secrets.';

  @override
  String get toolsLogsEmpty => 'No local logs';

  @override
  String get toolsLogsAll => 'All';

  @override
  String get toolsLogsSavedFilter => 'Saved';

  @override
  String get toolsLogsSavedOnly => 'Saved only';

  @override
  String get toolsLogsSave => 'Save log';

  @override
  String get toolsLogsUnsave => 'Remove from saved logs';

  @override
  String get toolsLogsExport => 'Export log';

  @override
  String get toolsLogsExported => 'Log exported';

  @override
  String get toolsLogsReadable => 'Readable text';

  @override
  String get toolsLogsRaw => 'Raw records';

  @override
  String get toolsLogsComment => 'Local comment';

  @override
  String get toolsLogsCommentHint =>
      'Record findings, reasons for a change or follow-up work';

  @override
  String get toolsLogsCommentNote =>
      'Comments are encrypted on this device and not synced. Original records and exported output stay unchanged. Clear the text and save to remove a comment.';

  @override
  String get toolsLogsReadableNote =>
      'Terminal text · 120 columns · Last 10,000 screen lines · Export keeps the original output';

  @override
  String get toolsLogsRawNote =>
      'Original output with record timestamps · Export omits timestamps';

  @override
  String get toolsLogsReplay => 'Replay';

  @override
  String get toolsLogsReplayNote =>
      'ANSI colors and recorded size · Legacy logs: 120 × 40 · Last 10,000 screen lines';

  @override
  String get toolsLogsReplayUnavailable =>
      'This log is empty or has no valid timestamps. Use readable text or raw records.';

  @override
  String get toolsLogsReplayPlay => 'Play';

  @override
  String get toolsLogsReplayPause => 'Pause';

  @override
  String get toolsLogsReplayRestart => 'Back to start';

  @override
  String get toolsLogsReplaySpeed => 'Playback speed';

  @override
  String toolsLogsRowMeta(String status, String size, String time) {
    return 'Encrypted locally · $status · $size · $time';
  }

  @override
  String get toolsLogsActive => 'Recording';

  @override
  String get toolsLogsStopped => 'Stopped';

  @override
  String get toolsLogsActiveDeleteTooltip =>
      'Stop recording before deleting an active log.';

  @override
  String get toolsLogsDeleteTooltip => 'Delete log';

  @override
  String get toolsAuditFilesNote =>
      'The file list does not attach host, user or comment metadata.';

  @override
  String get toolsLogsFilesNote =>
      'Session details are encrypted snapshots from log creation. Legacy logs have no session details. Logs stay on this device and are not synced.';

  @override
  String get toolsLogsSearch => 'Search hosts, users, logs or comments';

  @override
  String get toolsLogsDateFilter => 'Date';

  @override
  String get toolsLogsAllDates => 'All dates';

  @override
  String get toolsLogsToday => 'Today';

  @override
  String get toolsLogsWeek => 'Last 7 days';

  @override
  String get toolsLogsMonth => 'Last 30 days';

  @override
  String get toolsLogsNoMatch => 'No matching logs';

  @override
  String get toolsLogsLegacy => 'Legacy log';

  @override
  String get toolsLogsMetadataFailed => 'Details unreadable';

  @override
  String get toolsLogsUser => 'User';

  @override
  String get toolsLogsHost => 'Host / session';

  @override
  String get toolsLogsStatus => 'Status / size';

  @override
  String get toolsLogsRefresh => 'Refresh logs';

  @override
  String get toolsAuditTitle => 'Local MCP audit';

  @override
  String get toolsLogsTitle => 'Local encrypted logs';

  @override
  String get toolsClose => 'Close';

  @override
  String get toolsLogsAuthRequired =>
      'Verify the master password before viewing local logs.';

  @override
  String get toolsLogsAuthExpired => 'Authorization expired; verify again.';

  @override
  String get toolsLogsPanelSubtitle =>
      'Encrypted locally · Not synced · Sensitive authentication required before reading';

  @override
  String get toolsLogsReauthTitle => 'Verification required';

  @override
  String get toolsLogsReauthBody =>
      'Verify the master password before viewing local logs.';

  @override
  String get toolsLogsVerifyAndView => 'Verify and view';

  @override
  String get toolsForwardingNoSessionError => 'Select a connected SSH session.';

  @override
  String get toolsForwardingPortError =>
      'Listen port must be 0–65535; target port must be 1–65535.';

  @override
  String get toolsForwardingSessionLost =>
      'The session disconnected; the tunnel was not kept.';

  @override
  String get toolsForwardingCreateFailed =>
      'Failed to create the tunnel; the port may be occupied or the server may refuse it.';

  @override
  String get toolsForwardingLocal => 'Local forwarding';

  @override
  String get toolsForwardingRemote => 'Remote forwarding';

  @override
  String get toolsForwardingDynamic => 'Dynamic SOCKS5';

  @override
  String get toolsForwardingListenLabel => 'Listen port (0 = automatic)';

  @override
  String get toolsForwardingTargetHost => 'Target host';

  @override
  String get toolsForwardingTargetPort => 'Target port';

  @override
  String get toolsForwardingDynamicNote =>
      'Dynamic mode has no target fields; binding stays on local 127.0.0.1.';

  @override
  String get toolsForwardingRouteNote =>
      'Binding stays on local 127.0.0.1; the middle route is the selected SSH session.';

  @override
  String get toolsForwardingCreating => 'Creating…';

  @override
  String get toolsForwardingCreate => 'Create tunnel';

  @override
  String get toolsForwardingDialogTitle => 'SSH tunnels';

  @override
  String get toolsForwardingRunning => 'Running tunnels';

  @override
  String get toolsForwardingDialogNote =>
      'Each row closes only its running tunnel; nothing is saved as a forwarding profile.';

  @override
  String get toolsForwardingDialogEmpty =>
      'This session has no running tunnels.';

  @override
  String get toolsForwardingCloseTooltip => 'Close tunnel';

  @override
  String get toolsForwardingEmptyTitle => 'No SSH session available';

  @override
  String get toolsForwardingEmptyBody =>
      'Port forwarding only uses already connected SSH sessions; no connection is started automatically.';

  @override
  String get toolsForwardingGoHosts => 'Go to hosts';

  @override
  String get toolsForwardingCreatorTitle => 'Create for current session';

  @override
  String get toolsForwardingCreatorNote =>
      'Only a connected SSH session can originate a tunnel; the middle route is that session.';

  @override
  String get toolsForwardingSessionHint => 'Select a connected SSH session';

  @override
  String toolsForwardingSessionItem(String title) {
    return '$title · SSH · Connected';
  }

  @override
  String toolsForwardingRunningCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count running',
      one: '1 running',
    );
    return '$_temp0';
  }

  @override
  String get toolsForwardingRunningNote =>
      'Each row keeps its source session; close ends only that running tunnel.';

  @override
  String get toolsForwardingRunningEmpty => 'No running tunnels.';

  @override
  String toolsForwardingSource(String title, String status) {
    return 'Source $title · $status';
  }

  @override
  String get toolsForwardingConnected => 'Connected';

  @override
  String get toolsForwardingSessionEnded => 'Session ended';

  @override
  String get toolsForwardingTitle => 'Port forwarding';

  @override
  String get toolsForwardingDescription =>
      'Aggregates current SSH sessions; no persistent forwarding profile is saved.';

  @override
  String toolsForwardingSummary(int sessions, int running) {
    return '$sessions sessions · $running running';
  }

  @override
  String get toolsKnownUnknownAlgorithm => 'Unknown algorithm';

  @override
  String get toolsKnownCopied => 'Public fingerprint copied.';

  @override
  String get toolsKnownRemoveTitle => 'Remove known-host trust?';

  @override
  String toolsKnownRemoveBody(String endpoint, String algorithm) {
    return 'This removes the trust record for $endpoint ($algorithm).\nThe next connection to that endpoint will ask for trust again.';
  }

  @override
  String get toolsKnownRemoved => 'Host trust record removed.';

  @override
  String toolsKnownRemoveFailed(String endpoint) {
    return 'Could not remove $endpoint; the record was kept. Verify again or retry later.';
  }

  @override
  String get toolsKnownTitle => 'Known hosts';

  @override
  String get toolsKnownSubtitle => 'Local trust records · Not synced';

  @override
  String get toolsKnownDescription =>
      'Manage the SSH server fingerprints trusted on this device.';

  @override
  String toolsKnownCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pins',
      one: '1 pin',
    );
    return '$_temp0';
  }

  @override
  String get toolsKnownNote =>
      'A changed server key requires verification. Trust records only affect future connections and stay on this device.';

  @override
  String get knownImport => 'Import known_hosts';

  @override
  String get knownExport => 'Export known_hosts';

  @override
  String get knownExportFiltered => 'Export results';

  @override
  String get knownExportAll => 'All known hosts on this device';

  @override
  String knownExportQuery(String query) {
    return 'Search results for “$query”';
  }

  @override
  String knownExportSummary(int count, int skipped) {
    return 'Public keys to export: $count. Records skipped: $skipped.';
  }

  @override
  String get knownExportNote =>
      'The OpenSSH file contains readable hostnames, ports and public keys. Store it somewhere you trust.';

  @override
  String get knownExportMissing =>
      'Skipped records have no public key matching their trusted fingerprint. Reconnect and verify the host, or import its verified known_hosts entry, then try again.';

  @override
  String get knownExportSave => 'Save file';

  @override
  String knownExportDone(int count) {
    return 'Exported $count known hosts';
  }

  @override
  String get knownExportFailed =>
      'Could not export known_hosts. Verify authorization again and retry.';

  @override
  String get knownImportPreview => 'Import preview';

  @override
  String get knownImportNote =>
      'Select the server keys you have verified. Existing trust is kept unless you select its replacement. One key per endpoint can be stored.';

  @override
  String get knownImportFailed =>
      'Could not read known_hosts. Choose a UTF-8 file up to 2 MiB (maximum 20,000 lines).';

  @override
  String get knownImportChanged =>
      'Trust records changed after this preview. Reopen the file and review again; nothing was imported.';

  @override
  String get knownImportApply => 'Import selected';

  @override
  String get knownImportNew => 'New trust';

  @override
  String get knownImportSame => 'Already trusted';

  @override
  String get knownImportConflict => 'Different key · kept by default';

  @override
  String get knownImportCurrent => 'Current fingerprint';

  @override
  String get knownImportIncoming => 'Imported fingerprint';

  @override
  String get knownImportReplaceTitle => 'Replace selected host trust?';

  @override
  String get knownImportReplaceBody =>
      'The selected keys differ from the currently trusted fingerprints. Verify the imported fingerprints with the server administrator before replacing them. Only future connections are affected.';

  @override
  String get knownImportDone => 'Selected host trust imported';

  @override
  String knownImportSummary(int count, int skipped) {
    return '$count keys · $skipped skipped';
  }

  @override
  String get knownImportSkipped => 'Skipped lines';

  @override
  String knownImportLine(int line, String reason) {
    return 'Line $line: $reason';
  }

  @override
  String get knownImportComment => 'Comment';

  @override
  String get knownImportPattern =>
      'Hashed name, wildcard or negation is not supported';

  @override
  String get knownImportMarker =>
      'Certificate/revocation markers are not supported';

  @override
  String get knownImportInvalid =>
      'Invalid endpoint or unsupported/malformed public key';

  @override
  String get knownImportDuplicate => 'Duplicate key';

  @override
  String get knownDetails => 'Host trust details';

  @override
  String get knownDetailsEndpoint => 'Endpoint';

  @override
  String get knownDetailsAlgorithm => 'Key type';

  @override
  String get knownDetailsFingerprint => 'SHA256 fingerprint';

  @override
  String get toolsKnownSearch => 'Search endpoint, algorithm or fingerprint';

  @override
  String get toolsKnownCopyTooltip => 'Copy public fingerprint';

  @override
  String get toolsKnownRemovingTooltip => 'Removing trust record';

  @override
  String get toolsKnownRemoveTooltip => 'Remove trust record';

  @override
  String get toolsKnownNoMatchTitle => 'No matching trust records';

  @override
  String get toolsKnownEmptyTitle => 'No known hosts yet';

  @override
  String toolsKnownNoMatchBody(String query) {
    return '“$query” does not match an endpoint, algorithm or fingerprint.';
  }

  @override
  String get toolsKnownEmptyBody =>
      'After you connect to a host and confirm trust, its endpoint, algorithm and SHA256 fingerprint will appear here.';

  @override
  String get toolsSensitiveCredentialEditLabel =>
      'Modify credentials and host trust';

  @override
  String get toolsSensitiveCredentialEditPrompt =>
      'Verify the master password before modifying credentials or host trust';

  @override
  String get toolsSensitiveSecretRevealLabel => 'Show sensitive content';

  @override
  String get toolsSensitiveSecretRevealPrompt =>
      'Verify the master password before showing sensitive content';

  @override
  String get toolsSensitiveLogViewLabel => 'View local logs';

  @override
  String get toolsSensitiveLogViewPrompt =>
      'Verify the master password before viewing logs';

  @override
  String get toolsSensitiveMcpConfigureLabel => 'Configure MCP permissions';

  @override
  String get toolsSensitiveMcpConfigurePrompt =>
      'Verify the master password before configuring MCP';

  @override
  String get transportStatusConnecting => 'Connecting';

  @override
  String get connectionStepVerifyingHost => 'Verifying host identity';

  @override
  String get connectionStepAuthenticating => 'Authenticating';

  @override
  String get connectionStepOpeningShell => 'Opening session';

  @override
  String get transportStatusConnected => 'Connected';

  @override
  String get transportStatusDisconnected => 'Disconnected';

  @override
  String get transportStatusConnectFailed => 'Connection failed';

  @override
  String get transportStatusClosed => 'Closed';

  @override
  String get transportStatusStartFailed => 'Failed to start';

  @override
  String get transportStatusExited => 'Exited';

  @override
  String get transportStatusTelnetInsecure => 'Telnet · Unencrypted';

  @override
  String get transportStatusMoshConnected => 'Mosh · Connected';

  @override
  String transportStatusSerial(int baud, int bits, int stopBits) {
    return 'Serial · $baud · $bits/$stopBits';
  }

  @override
  String get transportStatusVncDirect => 'VNC · Direct, unencrypted';

  @override
  String get transportStatusVncTunnel => 'VNC · SSH tunnel';

  @override
  String get transportStatusRdpTls => 'RDP · TLS';

  @override
  String get transportProbeWaitingStart => 'Waiting to start probing';

  @override
  String get transportProbeWaiting => 'Waiting to sample';

  @override
  String get transportProbeSampling => 'Sampling…';

  @override
  String get transportProbeUpdated => 'Updated';

  @override
  String get transportProbeWaitingSample => 'Waiting for the next sample';

  @override
  String get transportProbePausedRetry => 'Probing paused. Retry manually.';

  @override
  String get transportProbePausedReconnect =>
      'Probing paused. Reconnect manually.';

  @override
  String get transportProbeUnsupported =>
      'Resource collection is not supported on this system.';

  @override
  String get transportProbePaused => 'Sampling paused';

  @override
  String transportProbePausedWith(String reason) {
    return '$reason; paused';
  }

  @override
  String get transportProbeTimeout => 'Sampling timed out; paused';

  @override
  String get transportProbeDataUnavailable =>
      'Sample data is unavailable; paused';

  @override
  String get transportProbeFailed => 'Sampling failed; paused';

  @override
  String get transportProbeProcessEmpty => 'No processes to show';

  @override
  String get transportProbeDockerEmpty => 'No running containers';

  @override
  String transportProbeUnavailablePermission(String target) {
    return '$target unavailable: permission denied';
  }

  @override
  String transportProbeUnavailableDocker(String target) {
    return '$target unavailable: the Docker service is not running';
  }

  @override
  String transportProbeUnavailableMissing(String target) {
    return '$target unavailable: not installed or not on PATH';
  }

  @override
  String transportProbeUnavailableDetail(String target, String detail) {
    return '$target unavailable: $detail';
  }

  @override
  String transportProbeUnavailableExit(String target, String code) {
    return '$target unavailable (exit code $code)';
  }

  @override
  String get transportProbeExitUnknown => 'unknown';

  @override
  String get transportProbeProcessLabel => 'Processes';

  @override
  String get transportProbeDockerLabel => 'Docker';

  @override
  String get transportProbeCancelled => 'Probing was cancelled.';

  @override
  String get transportProbeManualHostKey =>
      'Connect manually first and confirm the host identity.';

  @override
  String get transportProbeManualAuth =>
      'A manual connection is required for interactive authentication.';

  @override
  String transportMetricsSummary(String cpu, String used, String total) {
    return 'CPU $cpu% · Memory $used/$total GiB';
  }

  @override
  String transportMetricsNetwork(String receive, String transmit) {
    return '↓ $receive ↑ $transmit KiB/s';
  }

  @override
  String transportUptimeDays(int days, int hours) {
    return '${days}d ${hours}h';
  }

  @override
  String transportUptimeHours(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String transportUptimeMinutes(int minutes) {
    return '${minutes}m';
  }

  @override
  String transportUptimeSeconds(int seconds) {
    return '${seconds}s';
  }

  @override
  String get transportUptimeUnknown => '—';

  @override
  String get transportErrorHostKeySaved =>
      'Host key saved. Click Connect again.';

  @override
  String get transportErrorSessionNotConnected =>
      'The session is not connected yet.';

  @override
  String get transportErrorLogCloseFailed =>
      'Could not close the log; the tail may not be saved. Recording has stopped.';

  @override
  String get transportErrorLogSizeLimit =>
      'The log reached its size limit. Recording has stopped.';

  @override
  String get transportErrorLogWriteFailed =>
      'Log write failed; the terminal connection was kept.';

  @override
  String get transportErrorReadFailed => 'Could not read from the connection.';

  @override
  String get transportErrorInputRejected =>
      'Input was not accepted or its state is unknown. Check the terminal and type again.';

  @override
  String get transportErrorHiddenOverflow =>
      '[Output exceeded the buffer limit while locked]';

  @override
  String get transportErrorContextExpired =>
      'The connection context is no longer valid. Reconnect.';

  @override
  String get transportErrorSshConnect =>
      'Connection failed. Check the address, credentials, or host key.';

  @override
  String get transportErrorTelnetConnect => 'Telnet connection failed.';

  @override
  String get transportErrorMoshNetwork =>
      'Mosh network error. Close and reconnect with SSH.';

  @override
  String get transportErrorMoshStart =>
      'Mosh failed to start. Confirm mosh-server is installed and UDP is reachable, or use SSH.';

  @override
  String get transportErrorSerialOpen => 'Could not open the serial port.';

  @override
  String get transportErrorLocalShellUnsupported =>
      'Android does not provide a local shell.';

  @override
  String get transportErrorLocalShellOpen =>
      'Could not open the local terminal.';

  @override
  String get transportErrorClosePartial =>
      'Some session resources failed to close; the remaining connections were still cleaned up.';

  @override
  String get transportErrorListSeparator => '; ';

  @override
  String get transportRdpContextExpired =>
      'The RDP connection context is no longer valid.';

  @override
  String get transportRdpAuthentication => 'RDP sign-in';

  @override
  String transportRdpCredentialsPrompt(String host) {
    return 'Enter the missing Windows credentials for $host. They are used for this connection only.';
  }

  @override
  String get transportRdpAuthCancelled => 'RDP sign-in cancelled.';

  @override
  String get transportRdpCredentialsMissing =>
      'RDP sign-in requires a username and a password response.';

  @override
  String transportErrorRdpAuthentication(String code) {
    return 'RDP login failed during NLA authentication (FreeRDP $code). Check the Windows username, domain and password; certificate confirmation does not sign you in.';
  }

  @override
  String transportErrorRdpCertificateRejected(String code) {
    return 'RDP certificate was not accepted (FreeRDP $code). The connection stopped before Windows sign-in.';
  }

  @override
  String transportErrorRdpNetwork(String code) {
    return 'RDP server connection failed (FreeRDP $code). Check the address, current mapped port and server availability.';
  }

  @override
  String get transportErrorRdpInit => 'FreeRDP initialization failed.';

  @override
  String get transportErrorRdpStart =>
      'RDP could not start. Check the local FreeRDP library, jump host, and connection settings.';

  @override
  String transportErrorRdpConnect(String code) {
    return 'RDP connection failed (FreeRDP $code). Check authentication, the certificate, and server settings.';
  }

  @override
  String get transportVncChallengeLength => 'Invalid VNC challenge length.';

  @override
  String get transportVncMessageTooLarge => 'VNC message is too large.';

  @override
  String get transportVncDisconnected => 'VNC connection closed.';

  @override
  String get transportVncResolution =>
      'VNC resolution exceeds the 4096×4096 limit.';

  @override
  String get transportVncVersion => 'Only RFB 3.3/3.7/3.8 are supported.';

  @override
  String get transportVncRejected => 'The VNC server rejected the connection.';

  @override
  String get transportVncTlsUnsupported =>
      'The server requires unsupported TLS/VeNCrypt authentication. Configure an SSH jump host and a compatible VNC authentication method.';

  @override
  String get transportVncAuthUnsupported =>
      'Unsupported VNC authentication method.';

  @override
  String get transportVncAuthFailed =>
      'Incorrect VNC password or authentication failed.';

  @override
  String get transportVncNameTooLong => 'The VNC desktop name is too long.';

  @override
  String get transportVncTooManyRects =>
      'The VNC update has too many rectangles.';

  @override
  String get transportVncRectBounds =>
      'A VNC rectangle is outside the framebuffer.';

  @override
  String get transportVncCopyBounds =>
      'The VNC copy region is outside the framebuffer.';

  @override
  String get transportVncEncoding =>
      'The server sent an unnegotiated VNC encoding.';

  @override
  String get transportVncClipboardTooLarge => 'The VNC clipboard is too large.';

  @override
  String get transportVncUnknownMessage => 'Unknown VNC server message.';

  @override
  String get transportVncContextExpired =>
      'VNC authorization is no longer valid.';

  @override
  String get transportVncClosed => 'VNC is already closed.';

  @override
  String get transportErrorVncConnect =>
      'VNC connection failed. Check the address, password, and server authentication method.';

  @override
  String get transportErrorVncEnded =>
      'The VNC connection ended or received invalid data.';

  @override
  String get transportErrorSerialAndroid =>
      'Android does not provide local serial ports.';

  @override
  String get transportErrorSerialLibrary =>
      'Could not load libserialport. Install the system serial library.';

  @override
  String get transportErrorSerialInvalid => 'Invalid serial port settings.';

  @override
  String transportErrorSerialOperation(int code) {
    return 'Serial operation failed ($code). Check the device, whether it is in use, and permissions.';
  }

  @override
  String get transportErrorSerialClosed => 'The serial port is closed.';

  @override
  String get transportErrorSerialWriteLimit =>
      'Serial input exceeds the 64 KiB limit.';

  @override
  String get transportErrorSerialClosedUnknown =>
      'The serial port closed; the input result is unknown.';

  @override
  String get transportErrorSerialWriteTimeout =>
      'Serial write timed out; some data may have been sent.';

  @override
  String get transportErrorAgentAndroid =>
      'Android does not provide a desktop ssh-agent.';

  @override
  String get transportErrorAgentLength => 'Invalid ssh-agent request length.';

  @override
  String get transportErrorAgentSocket =>
      'SSH_AUTH_SOCK was not found. Start ssh-agent and load a key.';

  @override
  String get transportErrorAgentIncomplete => 'Incomplete ssh-agent response.';

  @override
  String get transportErrorAgentResponseTooLarge =>
      'ssh-agent response is too large.';

  @override
  String get transportErrorAgentResponseLength =>
      'Invalid ssh-agent response length.';

  @override
  String get transportErrorAgentListRejected =>
      'ssh-agent refused to list keys.';

  @override
  String get transportErrorAgentTooManyKeys => 'ssh-agent has too many keys.';

  @override
  String get transportErrorAgentSignRejected => 'ssh-agent refused to sign.';

  @override
  String get transportErrorAgentAlgorithmMismatch =>
      'ssh-agent signature algorithm does not match.';

  @override
  String get transportErrorAgentNoKeys =>
      'ssh-agent has no supported keys loaded.';

  @override
  String get transportErrorAgentTruncated => 'Agent data is truncated.';

  @override
  String get transportErrorAgentFieldTruncated => 'Agent field is truncated.';

  @override
  String get transportErrorAgentPipePath =>
      'Windows ssh-agent accepts only a local \\\\.\\pipe\\ named pipe.';

  @override
  String get transportErrorAgentBusy =>
      'Too many ssh-agent requests. Try again shortly.';

  @override
  String get transportErrorAgentTimeout => 'ssh-agent request timed out.';

  @override
  String transportErrorAgentPipeConnect(int code) {
    return 'Could not connect to the local ssh-agent (Windows $code). Start the OpenSSH Authentication Agent and load a key.';
  }

  @override
  String get transportErrorAgentPipeBusyTimeout =>
      'The ssh-agent pipe is busy; connection timed out.';

  @override
  String get transportErrorAgentEvent =>
      'Could not create the ssh-agent pipe event.';

  @override
  String transportErrorAgentPipeIo(int code) {
    return 'ssh-agent pipe read/write failed (Windows $code).';
  }

  @override
  String transportErrorAgentPipeIncomplete(int code) {
    return 'Incomplete ssh-agent response (Windows $code).';
  }

  @override
  String get transportErrorAgentPipeShort => 'Incomplete ssh-agent response.';

  @override
  String transportTunnelLocal(String listen, String target) {
    return '$listen → $target';
  }

  @override
  String transportTunnelRemote(String listen, String target) {
    return 'Remote $listen → $target';
  }

  @override
  String transportTunnelDynamic(String listen) {
    return 'SOCKS5 · $listen';
  }

  @override
  String get transportErrorRemoteForwardRejected =>
      'The server rejected the remote forward.';

  @override
  String get transportInputContextExpired =>
      'Input context is no longer valid. Type again.';

  @override
  String get transportInputQueueFull =>
      'The input queue is full; this input was not accepted.';

  @override
  String get transportInputStateUnknown =>
      'Input state is unknown or no longer valid. Check the terminal and type again.';

  @override
  String get transportInputDiscarded =>
      'Queued input was discarded and will not be replayed.';

  @override
  String get transportSampleLinuxOnly =>
      'Resource collection only supports Linux hosts.';

  @override
  String get transportSampleMissingCpu => 'The CPU sample is missing.';

  @override
  String get transportSampleInvalidCpu => 'The CPU sample is invalid.';

  @override
  String transportProbeCommandFailed(String code) {
    return 'Sampling command failed (exit code $code)';
  }

  @override
  String get transportProbeSessionClosed => 'The status panel is closed.';

  @override
  String get transportProbeSessionUnavailable => 'The session is unavailable.';

  @override
  String get workspaceLibraryTab => 'Host library';

  @override
  String get workspaceHomeTab => 'Home';

  @override
  String get workspaceHomeTitle => 'Home';

  @override
  String get workspaceHomeSubtitle =>
      'Connect to a host, or resume a recent session.';

  @override
  String get workspaceNewConnection => 'New connection';

  @override
  String get workspaceNewConnectionHint =>
      'host, host:port, user@host:port or [IPv6]';

  @override
  String get workspaceNewConnectionDraftNote =>
      'Opens an unsaved draft. Nothing is saved or connected until you choose save.';

  @override
  String get workspaceSearchOnlyHint =>
      'This text is not an explicit target, so it only filters saved hosts.';

  @override
  String get workspaceSavedHosts => 'Saved hosts';

  @override
  String workspaceMatchCount(int count) {
    return '$count shown';
  }

  @override
  String get workspaceNoSavedHosts => 'No saved hosts yet.';

  @override
  String get workspaceNoHostMatch => 'No saved host matches this search.';

  @override
  String get workspaceNoHosts => 'This vault has no saved hosts.';

  @override
  String get workspaceClearSearch => 'Clear search';

  @override
  String get workspaceLocalEntries => 'Local';

  @override
  String get workspaceLocalEntriesNote => 'Does not use the vault';

  @override
  String get workspaceLocalTerminal => 'Local terminal';

  @override
  String get workspaceSerial => 'Serial';

  @override
  String get workspaceRecent => 'Recent connections';

  @override
  String get workspaceRecentNote => 'Last 50, this device only';

  @override
  String get workspaceClearHistory => 'Clear';

  @override
  String get workspaceHistoryStorage =>
      'Encrypted on this device. Not synced and never reconnected automatically.';

  @override
  String get workspaceNoRecent => 'No recent connections.';

  @override
  String get workspaceOpenRecent => 'Open';

  @override
  String get workspaceRemoveRecent => 'Remove from history';

  @override
  String get workspaceQuickSwitch => 'Quick switch';

  @override
  String get workspaceQuickSwitchShortcut => 'Ctrl+Shift+K';

  @override
  String workspaceQuickSwitchSession(String status) {
    return '$status';
  }

  @override
  String get workspaceSettings => 'Settings';

  @override
  String get workspaceCloseSettings => 'Close settings';

  @override
  String get workspaceSettingsSubtitle => 'Local preferences and sync';

  @override
  String get workspaceStatusSettings => 'Settings · local preferences and sync';

  @override
  String get workspaceStatusHome => 'Home';

  @override
  String workspaceStatusLibrary(int hosts) {
    return '$hosts hosts';
  }

  @override
  String workspaceStatusCounts(int hosts, int scripts) {
    return '$hosts hosts · $scripts scripts';
  }

  @override
  String get workspaceReady => 'Ready';

  @override
  String get workspaceKindTerminal => 'Terminal';

  @override
  String workspaceStatusSession(String kind, String title, String status) {
    return '$kind · $title · $status';
  }

  @override
  String workspaceStatusSessionCompact(String kind, String status) {
    return '$kind · $status';
  }

  @override
  String get workspaceProbeDisabled => 'Probe disabled';

  @override
  String get workspaceRetryProbe => 'Retry probe';

  @override
  String get workspaceCloseFailed => 'Close did not finish. Try again.';

  @override
  String get workspaceHistoryUnchanged => 'History unchanged.';

  @override
  String get workspaceCloseSplitTitle => 'Close both sessions?';

  @override
  String workspaceCloseSplitBody(String names) {
    return 'This closes $names.';
  }

  @override
  String get workspaceSplitChoose => 'Choose a session to split';

  @override
  String get workspaceSplitFromHosts =>
      'Open a new session from the host library';

  @override
  String workspacePaneSemantic(String title, String state) {
    return '$title, $state';
  }

  @override
  String get workspacePaneCurrent => 'current pane';

  @override
  String get workspacePaneSplit => 'split pane';

  @override
  String get workspaceLock => 'Lock';

  @override
  String get workspaceLockApp => 'Lock app';

  @override
  String get workspaceLockUnavailable => 'Set a master password to lock';

  @override
  String get workspaceNavigationMenu => 'Resource navigation';

  @override
  String get workspaceHideNavigation => 'Hide navigation';

  @override
  String get workspaceShowNavigation => 'Show navigation';

  @override
  String get workspaceResourceHosts => 'Hosts';

  @override
  String get workspaceResourceKeys => 'Keys';

  @override
  String get workspaceResourceTunnels => 'Port forwarding';

  @override
  String get workspaceResourceScripts => 'Scripts';

  @override
  String get workspaceResourceKnownHosts => 'Known hosts';

  @override
  String get workspaceResourceLogs => 'Session logs';

  @override
  String get workspaceAllHosts => 'All hosts';

  @override
  String get workspaceImportConfig => 'Import';

  @override
  String get workspaceNewHost => 'New host';

  @override
  String get workspaceSearchHostsHint => 'Search hosts';

  @override
  String get workspaceHostSearchConnect =>
      'Find a host or enter ssh user@hostname…';

  @override
  String get workspaceHostSort => 'Sort hosts';

  @override
  String get workspaceHostGrid => 'Grid view';

  @override
  String get workspaceHostList => 'List view';

  @override
  String get workspaceSftpTitle => 'SFTP';

  @override
  String get workspaceSftpChooseHost => 'Select a host for file transfer';

  @override
  String get workspaceSwitchSessions => 'Open sessions';

  @override
  String get workspaceSwitchNavigation => 'Go to';

  @override
  String get workspaceSwitchActions => 'Quick actions';

  @override
  String get keyLibraryGenerate => 'Generate key pair';

  @override
  String get keyLibraryAlgorithm => 'Key type';

  @override
  String get keyLibraryGenerateNote =>
      'Generate locally and save in the encrypted vault. Add the public key to your server’s authorized_keys before connecting.';

  @override
  String get keyLibraryGenerateFailed =>
      'Could not generate the key pair. Please try again.';

  @override
  String get keyLibraryGenerating => 'Generating and saving…';

  @override
  String get keyLibraryGenerateSave => 'Generate and save';

  @override
  String get keyLibraryCopyPublic => 'Copy public key';

  @override
  String get keyLibraryPublicCopied => 'Public key copied';

  @override
  String get keyLibraryNew => 'New key';

  @override
  String get keyLibraryImport => 'Import key file';

  @override
  String get keyLibraryEdit => 'Key details';

  @override
  String get keyLibraryLegacy => 'Host credentials';

  @override
  String get keyLibrarySaved => 'Saved keys';

  @override
  String get keyLibraryEmpty => 'Keep your SSH keys in one place';

  @override
  String get keyLibraryNote =>
      'Keys are encrypted in your vault and can be reused by multiple hosts. When vault sync is enabled, keys sync with their host references. Update other clients before syncing.';

  @override
  String get keyLibraryName => 'Label';

  @override
  String get keyLibraryPrivate => 'Private key';

  @override
  String get keyLibraryReplace => 'Replacement private key (optional)';

  @override
  String get keyLibraryReplaceNote =>
      'Leave the private key empty to keep the saved key and passphrase. Pasting or importing a new key replaces both.';

  @override
  String get keyLibraryPublic => 'Public key';

  @override
  String get keyLibraryReferences => 'Host references';

  @override
  String get keyLibraryNoReferences => 'Not used by any hosts yet';

  @override
  String get keyLibraryChoose => 'Saved SSH key';

  @override
  String get keyLibraryNone => 'No saved key';

  @override
  String get keyLibraryInvalid =>
      'Enter a label and one valid SSH private key with its correct passphrase (maximum 1 MiB).';

  @override
  String get keyLibraryMissing =>
      'The referenced SSH key is missing or conflicts with another authentication method. Select a valid key again.';

  @override
  String get keyLibraryChanged =>
      'This key changed or was deleted. Reopen it before saving.';

  @override
  String get keyLibraryInUse =>
      'This key is used by hosts. Remove their references before deleting it.';

  @override
  String get keyLibraryDelete => 'Delete key?';

  @override
  String get keyLibraryDeleteNote =>
      'This removes the saved key from your vault. This action cannot be undone.';

  @override
  String get keyLibraryDiscard => 'Discard key changes?';

  @override
  String get keyLibraryDiscardNote => 'Your unsaved key changes will be lost.';

  @override
  String get keyLibraryImportFailed =>
      'Unable to read the key file. Choose a UTF-8 private key file smaller than 1 MiB.';

  @override
  String get forwardingRuleNew => 'New forwarding';

  @override
  String get forwardingWizardType => 'Select forwarding type';

  @override
  String get forwardingWizardHost => 'Label and SSH host';

  @override
  String get forwardingWizardPorts => 'Ports and destination';

  @override
  String get forwardingWizardReview => 'Review forwarding rule';

  @override
  String get forwardingWizardContinue => 'Continue';

  @override
  String get forwardingWizardBack => 'Back';

  @override
  String get forwardingWizardSkip => 'Skip wizard';

  @override
  String get forwardingWizardOpen => 'Open port forwarding wizard';

  @override
  String get forwardingWizardDevice => 'This device';

  @override
  String get forwardingWizardDestination => 'Destination';

  @override
  String get forwardingWizardLocalListen => 'Local listen port';

  @override
  String get forwardingWizardRemoteListen => 'SSH host listen port';

  @override
  String get forwardingWizardLoopback =>
      'Listen on 127.0.0.1; use 0 to assign a port';

  @override
  String get forwardingWizardAutomatic => '127.0.0.1 · Port assigned on start';

  @override
  String get forwardingWizardLocalPorts =>
      'The destination is reached from the SSH host. The listen port is on this device.';

  @override
  String get forwardingWizardRemotePorts =>
      'The destination is reached from this device. The listen port is on the SSH host.';

  @override
  String get forwardingWizardNameError =>
      'Enter a label of 1–100 characters without control characters.';

  @override
  String get forwardingWizardListenError =>
      'Enter 0–65535; 0 assigns a port automatically.';

  @override
  String get forwardingWizardTargetError =>
      'Enter a destination hostname or IP without whitespace.';

  @override
  String get forwardingWizardPortError =>
      'Enter a destination port from 1–65535.';

  @override
  String get forwardingRuleEdit => 'Forwarding details';

  @override
  String get forwardingRuleName => 'Label';

  @override
  String get forwardingRuleHost => 'SSH host';

  @override
  String get forwardingRuleSaved => 'Saved rules';

  @override
  String get forwardingRuleEmpty => 'Set up port forwarding';

  @override
  String get forwardingRuleNote =>
      'Save access to databases, web apps and other services. Rules stay encrypted on this device and only start when you choose Start.';

  @override
  String get forwardingRuleInvalid =>
      'Enter a label, a listen port from 0–65535 and a valid destination (port 1–65535).';

  @override
  String get forwardingRuleHostMissing =>
      'Select a saved SSH host. The previous host may have been removed or changed.';

  @override
  String get forwardingRuleChanged =>
      'The saved rule changed. Select it again before starting.';

  @override
  String get forwardingRuleStart => 'Start';

  @override
  String get forwardingRuleStop => 'Stop';

  @override
  String get forwardingRuleStopped => 'Stopped';

  @override
  String get forwardingRuleRunning => 'Running';

  @override
  String get forwardingRuleBusy => 'Starting…';

  @override
  String get forwardingRuleStopToEdit =>
      'Stop this rule before editing or deleting it. Closing the SSH tab also stops its tunnels.';

  @override
  String get forwardingRuleLocal => 'Local';

  @override
  String get forwardingRuleRemote => 'Remote';

  @override
  String get forwardingRuleDynamic => 'Dynamic';

  @override
  String get forwardingRuleLocalNote =>
      'This device → SSH host → destination. Listen address: 127.0.0.1 on this device.';

  @override
  String get forwardingRuleRemoteNote =>
      'SSH host → this device → destination. Listen address: 127.0.0.1 on the SSH host.';

  @override
  String get forwardingRuleDynamicNote =>
      'SOCKS5 proxy on this device → SSH host. Listen address: 127.0.0.1; no fixed destination.';

  @override
  String get forwardingRuleDiscard => 'Discard unsaved rule changes?';

  @override
  String get forwardingRuleDiscardNote =>
      'Saved rules and running tunnels will not be changed.';

  @override
  String get forwardingRuleDelete => 'Delete rule';

  @override
  String get forwardingRuleDeleteNote =>
      'Remove this saved configuration from this device?';

  @override
  String get workspaceClearHostSearch => 'Clear host search';

  @override
  String get workspaceAllGroups => 'All groups';

  @override
  String workspaceSavedHostCount(int count) {
    return '$count saved';
  }

  @override
  String workspaceFilteredHostCount(int count, int total) {
    return '$count of $total';
  }

  @override
  String workspaceHostCardSemantic(
    String protocol,
    String username,
    String address,
    int port,
  ) {
    return '$protocol, $username at $address:$port';
  }

  @override
  String get workspaceSelected => 'Selected';

  @override
  String get workspaceHostOpenHint => 'Double-click or press Enter to connect';

  @override
  String get workspaceHostDetails => 'Host details';

  @override
  String get workspaceBackToHosts => 'Back to hosts';

  @override
  String get workspaceEdit => 'Edit';

  @override
  String get workspaceConnect => 'Connect';

  @override
  String get workspaceDetailEmpty => 'Select a host to see details.';

  @override
  String get workspaceDetailEmptyHint => 'Tap a host to open details.';

  @override
  String get workspaceCredentialNone => 'No saved credential';

  @override
  String get workspaceCredentialSaved => 'Saved and hidden';

  @override
  String get workspaceCredential => 'Credential';

  @override
  String get workspaceAuthMethod => 'Authentication';

  @override
  String get workspaceAuthTelnet => 'Telnet';

  @override
  String get workspaceAuthAgent => 'ssh-agent';

  @override
  String get workspaceAuthKey => 'Private key';

  @override
  String get workspaceAuthPassword => 'Password';

  @override
  String get workspaceAuthNone => 'None';

  @override
  String get workspaceFieldName => 'Name';

  @override
  String get workspaceFieldProtocol => 'Protocol';

  @override
  String get workspaceFieldAddress => 'Address';

  @override
  String get workspaceFieldPort => 'Port';

  @override
  String get workspaceFieldUsername => 'Username';

  @override
  String get workspaceFieldGroup => 'Group';

  @override
  String get hostGroupsNew => 'New group';

  @override
  String get hostGroupsEdit => 'Rename or move group';

  @override
  String get hostGroupsName => 'Group name';

  @override
  String get hostGroupsParent => 'Parent group';

  @override
  String get hostGroupsRoot => 'Top level';

  @override
  String get hostGroupsEffect =>
      'Subgroups and their hosts move together. Open sessions stay connected.';

  @override
  String get hostGroupsInvalid =>
      'Enter a name without /, control characters, leading or trailing spaces, . or ..; choose a parent for nesting.';

  @override
  String get hostGroupsExists =>
      'A group already exists at that path. Choose another name or parent.';

  @override
  String get hostGroupsCycle =>
      'A group cannot move into itself or one of its subgroups.';

  @override
  String get hostGroupsChanged =>
      'The group changed. Reopen its management form and try again.';

  @override
  String get hostGroupsSaveFailed =>
      'Could not save the group. Your input and previous groups are kept; try again.';

  @override
  String get hostGroupsEmpty => 'This group has no hosts yet';

  @override
  String get hostGroupsHelper =>
      'Use / for nested groups, e.g. Production/Web.';

  @override
  String get hostGroupsBrowse => 'Subgroups · counts include descendant hosts';

  @override
  String get workspaceHostTags => 'Tags';

  @override
  String get hostTagsHelper =>
      'Separate tags with commas. Select multiple tags to match all. Up to 20 tags, 40 characters each.';

  @override
  String get hostTagsInvalid =>
      'Use up to 20 tags, 40 characters each, without commas or control characters inside a tag.';

  @override
  String get hostTagsChoose => 'Choose an existing tag';

  @override
  String get hostTagsNoExisting => 'No existing tags';

  @override
  String get hostTagsFilterHint => 'Match all selected tags';

  @override
  String get hostClearFilters => 'Clear filters';

  @override
  String get workspaceSectionConnection => 'Connection';

  @override
  String get workspaceConnectionEditVault => 'Edit in vault';

  @override
  String get workspaceSectionAuth => 'Authentication';

  @override
  String get workspaceSectionStatus => 'Server status';

  @override
  String get workspaceSectionJumps => 'Jump hosts';

  @override
  String get workspaceProbeSetting => 'Periodic status probe';

  @override
  String get workspaceProbeOn => 'On';

  @override
  String get workspaceProbeOff => 'Off';

  @override
  String get workspaceJumpMissing => 'Missing jump host';

  @override
  String get workspaceUngrouped => 'Ungrouped';

  @override
  String get workspaceOpenHostOverview => 'Host list';

  @override
  String get workspaceNewLocalSession => 'Local terminal';

  @override
  String workspaceRecentSubtitle(String kind, String time, int count) {
    return '$kind · $time · $count connections';
  }

  @override
  String workspaceTerminalOutputKept(String status) {
    return '$status. Terminal output is preserved.';
  }

  @override
  String get workspaceReconnect => 'Reconnect';

  @override
  String get workspaceReconnecting => 'Reconnecting…';

  @override
  String get workspaceFilesNeedSsh => 'File transfer needs an SSH host.';

  @override
  String get workspaceProtocolChangedReopen =>
      'The host protocol changed. Reopen it from the host library.';

  @override
  String get workspaceProbeCpuUnknown => 'CPU — · Memory —';

  @override
  String workspaceProbeUptime(String value) {
    return 'Uptime $value';
  }

  @override
  String get workspaceProbeSampling => 'Sampling';

  @override
  String get workspaceLockNeedsUnlock => 'Unlock salp first';

  @override
  String workspaceRecoveryCleaned(int count) {
    return 'The previous download was interrupted; cleaned $count temporary files.';
  }

  @override
  String workspaceRecoveryUncertain(int count) {
    return '$count files have an unknown completion state; check the destination.';
  }

  @override
  String workspaceRecoveryPending(int count) {
    return '$count temporary files cannot be cleaned yet; restore destination access and reopen the app.';
  }

  @override
  String get workspaceDismiss => 'Got it';

  @override
  String get workspaceProbePausedHidden => 'App hidden; sampling paused';

  @override
  String get workspaceProbePausedLocked =>
      'App locked; waiting for manual retry';

  @override
  String get workspaceMasterPasswordIncorrect => 'Incorrect master password';

  @override
  String get workspaceRecentRecordFailed =>
      'Connected, but the recent record could not be saved.';

  @override
  String get workspaceVncConfirmTitle => 'Connect to unencrypted VNC?';

  @override
  String get workspaceVncConfirmBody =>
      'Direct VNC video and keyboard input are unencrypted, and legacy password authentication is weak. Use it only on a trusted network or configure an SSH jump host.';

  @override
  String get workspaceRdpCertTitle => 'Verify RDP certificate';

  @override
  String workspaceRdpCertBody(String details) {
    return 'The system cannot trust this certificate automatically. Verify the details below through a trusted channel; confirmation applies only to this connection.\n\n$details';
  }

  @override
  String get workspaceHostActions => 'Host actions';

  @override
  String get workspaceDeleteHostTitle => 'Delete host?';

  @override
  String workspaceDeleteHostBody(String host) {
    return '$host\nThis removes the host configuration and saved credentials, not remote data.';
  }

  @override
  String get workspaceJumpHostInUse =>
      'This host is still used as a jump host; update those paths first.';

  @override
  String get workspaceDeleteIncomplete =>
      'Delete did not finish; the existing configuration was preserved.';

  @override
  String get workspaceConnectDesktop => 'Connect desktop';

  @override
  String get workspaceConnectTerminal => 'Connect terminal';

  @override
  String get workspaceOpenFileTransfer => 'Open file transfer';

  @override
  String get workspaceDuplicateConfig => 'Duplicate configuration';

  @override
  String get workspaceHostHighlight => 'Highlight rules for this host';

  @override
  String get workspaceDelete => 'Delete';

  @override
  String get workspaceSplitLayout => 'Split and layout';

  @override
  String get workspaceSplitApart => 'Separate split';

  @override
  String get workspaceSplitAxis => 'Switch split direction';

  @override
  String get workspaceClosePane => 'Close this pane';

  @override
  String get workspaceCloseCurrentPane => 'Close current pane';

  @override
  String get workspaceLocalHost => 'This machine';

  @override
  String get workspaceSshTunnel => 'SSH tunnel';

  @override
  String get workspaceFindTerminalShortcut => 'Find in terminal (Ctrl+Shift+F)';

  @override
  String get workspaceOpenSftpTab => 'Open a separate SFTP tab';

  @override
  String get workspaceToggleSplit => 'Toggle split';

  @override
  String get workspaceSessionTools => 'Session tools';

  @override
  String get workspaceSplit => 'Split';

  @override
  String workspaceCopySelectionShortcut(String shortcut) {
    return 'Copy selection ($shortcut)';
  }

  @override
  String workspacePasteShortcut(String shortcut) {
    return 'Paste ($shortcut)';
  }

  @override
  String workspaceSelectAllShortcut(String shortcut) {
    return 'Select all output ($shortcut)';
  }

  @override
  String get workspaceFindTerminal => 'Find in terminal';

  @override
  String get workspaceCommandSnippets => 'Command snippets';

  @override
  String get workspaceStartEncryptedLog => 'Start local encrypted log';

  @override
  String get workspaceStopLogging => 'Stop logging';

  @override
  String get workspaceViewLocalLogs => 'View local logs';

  @override
  String get workspaceLogRecordTitle => 'Record this session\'s output?';

  @override
  String workspaceLogRecordBody(String policy) {
    return '$policy Change this in “View local logs → Log settings”.';
  }

  @override
  String get workspaceLogCreateFailed => 'Could not create the log';

  @override
  String get workspaceCloseBanner => 'Dismiss';

  @override
  String get workspaceCloseSession => 'Close session';

  @override
  String get workspaceCloseSplitSession => 'Close split session';

  @override
  String get workspaceSessionUnavailable => 'Session unavailable';

  @override
  String get workspaceSystemLockTitle => 'Waiting for system unlock';

  @override
  String get workspaceSystemLockBody =>
      'Connections are preserved; waiting for the system session to resume (depends on the OS lock policy).';

  @override
  String get workspaceLockedTitle => 'salp is locked';

  @override
  String get workspaceSystemAuthNoPassword =>
      'No app master password is set. salp only observes system session lock/unlock events and waits for the system session to resume.';

  @override
  String get workspaceSystemAuthEventsCannotVerify =>
      'These events cannot verify that a credential challenge occurred. Without an app master password, this path depends on the system lock-screen security policy.';

  @override
  String get workspaceSystemAuthRecommend =>
      'Enable a system lock-screen credential (password, PIN, biometrics, etc.), then lock and unlock the system session.';

  @override
  String get workspaceSystemAuthAppVerification =>
      'For app-level verification, set a master password before locking.';

  @override
  String get workspaceSystemAuthConnectionsPreserved =>
      'Connections are preserved; waiting for the system session to resume. OS lock/unlock events only indicate session state changes, not completed credential verification.';

  @override
  String get workspaceLockKeepWorking =>
      'Connections are preserved; unlock to continue working.';

  @override
  String get workspaceMasterPassword => 'Master password';

  @override
  String get workspaceVerifying => 'Verifying…';

  @override
  String get workspaceUnlock => 'Unlock';

  @override
  String get workspaceUnlockFailed =>
      'Incorrect master password or verification failed';

  @override
  String get workspaceUnlockStale => 'Unlock expired; the app remains locked';

  @override
  String get hostEditorHostKeyFirstTitle =>
      'Confirm the host key for the first connection';

  @override
  String get hostEditorHostKeyChangedTitle => 'Host key changed';

  @override
  String get hostEditorHostKeyFirstBody =>
      'Verify the fingerprint through a trusted channel. After saving, click connect again.';

  @override
  String get hostEditorHostKeyChangedBody =>
      'Connection blocked. Verify why the key changed; after saving the new key, reconnect.';

  @override
  String get hostEditorHostKeyPrevious => 'Previously saved key';

  @override
  String get hostEditorCancel => 'Cancel';

  @override
  String get hostEditorTrustAndSaveKey => 'Trust and save this key';

  @override
  String get hostEditorServerAuth => 'Server authentication';

  @override
  String get hostEditorContinue => 'Continue';

  @override
  String get hostEditorConfirm => 'Confirm';

  @override
  String get hostEditorOk => 'OK';

  @override
  String hostEditorCopyName(String label) {
    return 'Copy of $label';
  }

  @override
  String hostEditorCopyNameIndex(String label, int index) {
    return 'Copy $index of $label';
  }

  @override
  String get hostEditorAddressRequired => 'Enter a host name or IP address';

  @override
  String get hostEditorAddressInvalid =>
      'The address must not contain a protocol, path, username or spaces';

  @override
  String get hostEditorPortInvalid =>
      'The port must be an integer from 1 to 65535';

  @override
  String get hostEditorUsernameRequired => 'Enter the login username';

  @override
  String get hostEditorJumpUnavailable =>
      'An unavailable jump host is selected. Remove or reselect it before saving.';

  @override
  String get hostEditorEditExpired =>
      'This edit is no longer valid. Close the editor and open it again.';

  @override
  String get hostEditorSaveFailed =>
      'Save failed; check the system secure storage and disk space';

  @override
  String get hostEditorDiscardNewTitle => 'Discard unsaved host?';

  @override
  String get hostEditorDiscardBody =>
      'Closing discards these changes; saved hosts are unaffected.';

  @override
  String get hostEditorContinueEditing => 'Continue editing';

  @override
  String get hostEditorDiscardChanges => 'Discard changes';

  @override
  String get hostEditorSaveNewTitle => 'Save new host?';

  @override
  String get hostEditorSaveChangesTitle => 'Save unsaved changes?';

  @override
  String get hostEditorSaveChoiceBody =>
      'Save these changes, discard them and continue, or return to editing.';

  @override
  String get hostEditorSave => 'Save';

  @override
  String get hostEditorChooseGroup => 'Choose an existing group';

  @override
  String get hostEditorCopyTitle => 'Duplicate host';

  @override
  String get hostEditorCreateTitle => 'New host';

  @override
  String get hostEditorEditTitle => 'Edit host';

  @override
  String hostEditorCopyNote(String host) {
    return 'Reuses the connection and authentication data of “$host”, saved as an independently editable copy.';
  }

  @override
  String get hostEditorSectionJumps => 'Jump hosts';

  @override
  String get hostEditorProbeSubtitle =>
      'Off by default; pauses after a failed sample and waits for manual retry.';

  @override
  String get hostEditorProbeInterval => 'Probe interval';

  @override
  String hostEditorSeconds(int value) {
    return '$value s';
  }

  @override
  String hostEditorMinutes(int value) {
    return '$value min';
  }

  @override
  String get hostEditorProbePersistent =>
      'Keeps a separate SSH connection; after an unexpected disconnect, retry manually.';

  @override
  String get hostEditorProbeRelease =>
      'Releases the temporary SSH connection after each sample and reconnects next cycle.';

  @override
  String get hostEditorUseAgent => 'Use this machine\'s ssh-agent';

  @override
  String get hostEditorUseAgentSubtitle =>
      'Sign locally with already loaded keys';

  @override
  String get hostEditorPassword => 'Password';

  @override
  String get hostEditorNoKey => 'No private key selected';

  @override
  String get hostEditorKeyLoaded => 'Private key loaded (encrypted at rest)';

  @override
  String get hostEditorKeyReadFailed =>
      'Private key read failed, exceeded 1 MiB, or the authorization expired';

  @override
  String get hostEditorChooseKey => 'Choose private key';

  @override
  String get hostEditorRemoveKey => 'Remove private key';

  @override
  String get hostEditorPassphrase => 'Private key passphrase';

  @override
  String hostEditorProtocolPasswordOnly(String protocol) {
    return '$protocol uses password authentication only; SSH keys and the local ssh-agent are not used.';
  }

  @override
  String get hostEditorTelnetNote =>
      'Telnet has no built-in authentication; enter login credentials in the terminal after connecting.';

  @override
  String get hostEditorJumpHint =>
      'Builds the SSH path in add order, up to 8 hosts.';

  @override
  String get hostEditorJumpMissingRow => 'Jump host no longer exists';

  @override
  String get hostEditorChooseJump => 'Choose SSH or Mosh host';

  @override
  String hostEditorRemoveJump(int index) {
    return 'Remove jump host $index';
  }

  @override
  String get hostEditorAddJump => 'Add jump host';

  @override
  String get hostEditorSaving => 'Saving…';

  @override
  String get hostEditorSaveHost => 'Save host';

  @override
  String get hostEditorSaveAndConnect => 'Save and connect';

  @override
  String get hostEditorUnsaved => 'Unsaved';

  @override
  String get auxImportNyaPasswordTitle => 'Unlock NyaTerm backup';

  @override
  String get auxImportNyaPasswordLabel => 'Backup password';

  @override
  String get auxImportNyaPasswordRequired => 'Enter the backup password';

  @override
  String get auxImportNyaPasswordRetry =>
      'The password is incorrect or this backup cannot be opened. Try again.';

  @override
  String get auxImportNyaUnsupported =>
      'This NyaTerm backup uses an unsupported format, version, or encryption parameter; nothing was imported';

  @override
  String get auxImportNyaCorrupt =>
      'This NyaTerm backup is truncated or corrupt; nothing was imported';

  @override
  String get auxImportNyaTooLarge =>
      'This NyaTerm backup exceeds the supported size limit';

  @override
  String auxImportNyaCredentialsReady(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count credentials will be imported',
      one: '1 credential will be imported',
      zero: 'No credentials to import',
    );
    return '$_temp0';
  }

  @override
  String get auxImportNyaCredentialNoticeTitle => 'Import saved credentials?';

  @override
  String get auxImportNyaCredentialNotice =>
      'This backup contains credentials that will be stored in the Salp vault for the new hosts. If cloud sync is enabled, they may be included in syncEntries(). Existing hosts and credentials are not overwritten. Continue?';

  @override
  String get auxImportNyaCredentialConfirm => 'Import credentials';

  @override
  String get auxImportNyaPreviewStale =>
      'Existing hosts changed after the preview; nothing was imported. Preview again.';

  @override
  String get storageImportNyaSessionsInvalid =>
      'NyaTerm snapshot sessions are missing or invalid; nothing was imported';

  @override
  String get storageImportNyaSnapshotCorrupt =>
      'NyaTerm snapshot data is malformed; nothing was imported';

  @override
  String storageImportNyaHostConflict(String context) {
    return '$context: a host with the same ID or address already exists; the host and its credential were skipped';
  }

  @override
  String storageImportNyaDuplicateConnection(String context) {
    return '$context: duplicate NyaTerm connection ID; the host was skipped';
  }

  @override
  String storageImportNyaProxySkipped(String context) {
    return '$context: the connection uses a proxy profile; the host was skipped — configure the proxy manually';
  }

  @override
  String storageImportNyaHostKeyAliasSkipped(String context) {
    return '$context: the connection uses an SSH host-key alias that cannot be represented; the host was skipped';
  }

  @override
  String storageImportNyaNetworkUnsupported(String context) {
    return '$context: unsupported NyaTerm network settings; the host was skipped';
  }

  @override
  String storageImportNyaJumpUnresolved(String context) {
    return '$context: the jump host is missing, is not SSH, or was skipped; the host was skipped';
  }

  @override
  String storageImportNyaJumpCycle(String context) {
    return '$context: jump hosts form a cycle; the host was skipped';
  }

  @override
  String storageImportNyaJumpInvalid(String context) {
    return '$context: jump path is duplicated or too long; the host was skipped';
  }

  @override
  String storageImportNyaGroupUnresolved(String context) {
    return '$context: the NyaTerm group was not found; the host is imported without a group';
  }

  @override
  String storageImportNyaGroupInvalid(int count) {
    return '$count NyaTerm group relationships were invalid; affected hosts use the root group';
  }

  @override
  String storageImportNyaGroupNameSanitized(int count) {
    return '$count NyaTerm group names contained a path separator and were normalized';
  }

  @override
  String storageImportNyaAccountMissing(String context) {
    return '$context: the referenced saved account was not found; no credential was imported';
  }

  @override
  String storageImportNyaAccountPasswordMissing(String context) {
    return '$context: the saved account password is empty or could not be decrypted; no password was imported';
  }

  @override
  String storageImportNyaKeyMissing(String context) {
    return '$context: the referenced SSH key was not found; no private key was imported';
  }

  @override
  String storageImportNyaKeyDataMissing(String context) {
    return '$context: the referenced SSH key has no private key data; no private key was imported';
  }

  @override
  String storageImportNyaPasswordLocked(String context) {
    return '$context: the inline password is locked or unreadable; no password was imported';
  }

  @override
  String storageImportNyaPasswordUnavailable(String context) {
    return '$context: no usable password was found for the selected authentication source';
  }

  @override
  String storageImportNyaPasswordSourceUnknown(String context) {
    return '$context: unknown password source; no password was imported';
  }

  @override
  String storageImportNyaUsernameSourceUnknown(String context) {
    return '$context: unknown username source; the connection username was used';
  }

  @override
  String storageImportNyaKeyRefIgnored(String context) {
    return '$context: a key reference is present but the authentication mode is not key; the key was not imported';
  }

  @override
  String storageImportNyaOtpSkipped(String context) {
    return '$context: OTP authentication is not imported; configure it manually';
  }

  @override
  String storageImportNyaOtpEntriesSkipped(int count) {
    return '$count OTP entries in the backup were not imported';
  }

  @override
  String storageImportNyaCertificateSkipped(String context) {
    return '$context: the SSH certificate is not imported and was not written as a private key';
  }

  @override
  String storageImportNyaAgentSkipped(String context) {
    return '$context: SSH agent authentication is not imported; configure authentication manually';
  }

  @override
  String storageImportNyaAuthModeUnsupported(String context, String mode) {
    return '$context: NyaTerm authentication mode $mode is not supported; the host was imported without credentials';
  }

  @override
  String storageImportNyaAuthFieldsUnknown(String context, String fields) {
    return '$context: unknown authentication fields were not imported: $fields';
  }

  @override
  String get storageImportNyaMasterKeyUnavailable =>
      'Stored NyaTerm credentials could not be decrypted with this backup; hosts were imported without credentials';

  @override
  String get storageImportNyaSecretDecryptFailed =>
      'Some NyaTerm credential fields could not be decrypted; they were not imported';

  @override
  String storageImportNyaExtraAccountsSkipped(int count) {
    return '$count saved NyaTerm accounts are not linked to imported hosts and were not imported';
  }

  @override
  String storageImportNyaExtraKeysSkipped(int count) {
    return '$count saved NyaTerm SSH keys are not linked to imported hosts and were not imported';
  }

  @override
  String storageImportNyaSavedCredentialsSkipped(int count) {
    return '$count NyaTerm terminal auto-fill credentials are not linked to a host and were not imported';
  }

  @override
  String storageImportNyaProxiesSkipped(int count) {
    return '$count proxy profiles in the backup were not imported';
  }

  @override
  String storageImportNyaEntitiesSkipped(String entities) {
    return 'NyaTerm data not imported: $entities';
  }

  @override
  String storageImportNyaRecordsInvalid(int count) {
    return '$count NyaTerm credential records had an invalid format and were not imported';
  }

  @override
  String storageImportNyaDuplicateRecords(int count) {
    return '$count NyaTerm credential records had duplicate IDs; the first entry was used';
  }

  @override
  String get fleetDashboard => 'Dashboard';

  @override
  String get fleetOnline => 'Online';

  @override
  String get fleetIdle => 'Unknown';

  @override
  String get fleetPaused => 'Paused';

  @override
  String get fleetTree => 'Host tree';

  @override
  String get fleetDisplay => 'Wall display';

  @override
  String get fleetLayout => 'Workspace layout';

  @override
  String get fleetClassic => 'Classic';

  @override
  String get fleetFocus => 'Terminal first';

  @override
  String get fleetMinimal => 'Minimal';

  @override
  String get fleetHost => 'Host first';

  @override
  String get fleetOverview => 'Overview';

  @override
  String get fleetSessions => 'Sessions';

  @override
  String get fleetNoSamples => 'No current sample';

  @override
  String get fleetActivity => 'Last connected';

  @override
  String get fleetMetrics => 'Monitoring';

  @override
  String get fleetReset => 'Show all';

  @override
  String get fleetSaveError => 'Could not save layout';

  @override
  String get fleetTools => 'Host tools';

  @override
  String get fleetNext => 'Next group';

  @override
  String get fleetPrevious => 'Previous group';

  @override
  String get scriptFolder => 'Folder (use / for subfolders)';

  @override
  String get scriptNotes => 'Notes';

  @override
  String get scriptAllFolders => 'All folders';

  @override
  String get scriptUnfiled => 'Unfiled';

  @override
  String get scriptImport => 'Import JSON';

  @override
  String get scriptExport => 'Export JSON';

  @override
  String get scriptImportInvalid =>
      'Import failed. Check JSON, field limits and vault availability. Nothing was imported.';

  @override
  String get scriptImported => 'Scripts imported';

  @override
  String get scriptParametersRequired => 'Fill every parameter before pasting.';

  @override
  String get scriptParametersHint =>
      'Define parameters by surrounding a name with two opening and two closing braces. Values are inserted literally; add shell quoting in the script when needed. Values are not saved.';

  @override
  String get scriptPreview => 'Paste preview';

  @override
  String get scriptTransferNote =>
      'Local JSON includes script text, folders and notes in plain text. Copy the export to a local file, or paste it here to import. Existing names are never overwritten.';

  @override
  String get scriptDetailsInvalid =>
      'Use a folder path up to 256 characters, without empty, dot or parent segments. Notes allow up to 8192 characters.';

  @override
  String get auxServerHistory => 'CPU history · last 5 min';

  @override
  String get auxServerDisk => 'Disk';

  @override
  String get auxServerIo => 'Disk I/O';

  @override
  String get auxServerTemperature => 'Temperature';

  @override
  String get auxServerAlerts => 'Alerts';

  @override
  String get auxServerAlertTriggered => 'A server metric crossed its threshold';

  @override
  String get auxServerAlertClear => 'All metrics are below thresholds';

  @override
  String get auxServerAlertThresholds => 'Alert thresholds';

  @override
  String get auxServerAlertHistory => 'Recent alerts';

  @override
  String get auxServerCpuThreshold => 'CPU';

  @override
  String get auxServerMemoryThreshold => 'Memory';

  @override
  String get auxServerTemperatureThreshold => 'Temperature';

  @override
  String get auxServerNotify => 'Notify me';

  @override
  String get workspaceAddPane => 'Add split pane';

  @override
  String get workspaceZoomPane => 'Zoom pane';

  @override
  String get workspaceRestorePanes => 'Restore panes';

  @override
  String get workspaceLayouts => 'Workspace layouts';

  @override
  String get workspaceSaveLayout => 'Save current layouts';

  @override
  String get workspaceRestoreLayout => 'Restore saved layouts';

  @override
  String get workspaceLayoutDisconnected => 'Restored layout · disconnected';

  @override
  String get workspaceLayoutFailed =>
      'Unable to save or restore workspace layouts';

  @override
  String get containerTitle => 'Containers';

  @override
  String get containerOwnership =>
      'Uses remote account permissions. When set, io.salp.owner must match the remote UID.';

  @override
  String get containerLogs => 'Logs (last 100 lines)';

  @override
  String get containerDetails => 'Logs / statistics';

  @override
  String get containerRefresh => 'Refresh';

  @override
  String get containerEmpty => 'No containers in this runtime.';

  @override
  String get containerStart => 'Start';

  @override
  String get containerStop => 'Stop';

  @override
  String get containerRestart => 'Restart';

  @override
  String get containerCancel => 'Cancel';

  @override
  String get containerConfirm => 'Confirm';

  @override
  String containerConfirmAction(String action, String name) {
    return '$action container $name?';
  }

  @override
  String containerCommandFailed(String detail) {
    return 'Container command failed: $detail';
  }

  @override
  String get containerMemory => 'Memory';

  @override
  String get containerNoSamples => 'Refresh details to collect statistics.';

  @override
  String get containerNoLogs => 'No log output.';

  @override
  String get containerSamples => 'Recent samples (up to 30)';

  @override
  String get filesEditorOpen => 'Edit / preview';

  @override
  String get filesEditorSave => 'Save';

  @override
  String get filesEditorSaved => 'Saved to remote';

  @override
  String get filesEditorReady => 'UTF-8 · Ctrl/⌘+S to save';

  @override
  String get filesEditorPreview => 'Read-only preview';

  @override
  String get filesEditorEmpty => 'Empty file';

  @override
  String get filesEditorUnsaved => 'Unsaved changes';

  @override
  String get filesEditorDiscardPrompt =>
      'Discard your changes and close this file?';

  @override
  String get filesEditorDiscard => 'Discard changes';

  @override
  String get filesEditorConflict =>
      'The remote file changed. Your edits are kept. Reload discards your edits; overwrite replaces the detected remote version.';

  @override
  String get filesEditorReload => 'Reload remote';

  @override
  String get filesEditorOverwrite => 'Overwrite remote';

  @override
  String get filesEditorSaveFailed =>
      'Save failed. Your edits are kept. Check the connection, permissions, size limit and server atomic rename support before retrying.';

  @override
  String get filesEditorReloadFailed =>
      'Could not reload a UTF-8 text file. Your edits are kept.';

  @override
  String get filesEditorUnsupported =>
      'This is not a supported UTF-8 text or image file. Download it to open externally.';

  @override
  String get filesEditorImageFailed => 'Unable to decode this image.';

  @override
  String get filesEditorRegularOnly =>
      'Only regular files can be edited or previewed. Symbolic links are not followed.';

  @override
  String get filesEditorReadChanged =>
      'The remote file changed while being read. Open it again.';

  @override
  String get themePresetDracula => 'Dracula';

  @override
  String get themePresetNord => 'Nord';

  @override
  String get themePresetCatppuccin => 'Catppuccin';

  @override
  String get themePresetTokyoNight => 'Tokyo Night';

  @override
  String get themePresetGruvbox => 'Gruvbox';

  @override
  String get themeImport => 'Import theme JSON';

  @override
  String get themeExport => 'Export theme JSON';

  @override
  String get themeImportFailed => 'Could not import theme JSON';

  @override
  String get themeExportFailed => 'Could not export theme JSON';

  @override
  String themeCustomActive(String name) {
    return 'Custom theme: $name';
  }

  @override
  String get hostBulkSelect => 'Select hosts';

  @override
  String get hostBulkSelectVisible => 'Select visible';

  @override
  String hostBulkTitle(int count) {
    return 'Edit $count hosts';
  }

  @override
  String get hostBulkHelp =>
      'Enable fields to change. Group moves also resolve inherited values. Review every selected host before saving.';

  @override
  String get hostBulkReview => 'Review changes';

  @override
  String get hostBulkReplaceTags => 'Replace tags (empty clears all)';

  @override
  String get hostBulkAddTags => 'Add tags';

  @override
  String get hostBulkRemoveTags => 'Remove tags';

  @override
  String get hostDefaultsTitle => 'Group defaults';

  @override
  String get hostDefaultsGlobal => 'Global defaults';

  @override
  String get hostDefaultsInherited => 'Inherited';

  @override
  String get hostDefaultsUseInherited => 'Use inherited value';

  @override
  String get hostDefaultsHelp =>
      'Unchecked fields inherit from the parent, then global defaults. Changes also update hosts using inherited values; explicit overrides are preserved.';

  @override
  String get hostDefaultsInvalid =>
      'Invalid connection defaults. Check username, port and protocol.';

  @override
  String get hostDefaultsOverride => 'Host override';

  @override
  String get hostBulkChanged =>
      'Hosts or defaults changed. Close this form and reopen it to review the latest values.';

  @override
  String get shortcutNextTab => 'Next tab';

  @override
  String get shortcutRecord => 'Record shortcut';

  @override
  String get shortcutRecordHint =>
      'Press a shortcut. Enter saves; Esc cancels.';

  @override
  String get shortcutConflict => 'Conflicts with';

  @override
  String get shortcutUnsafe =>
      'Use a modifier for typing keys. Ctrl+B is reserved for prefix mode.';

  @override
  String get shortcutCancel => 'Cancel';

  @override
  String get shortcutSave => 'Save';

  @override
  String get shortcutRestore => 'Restore default';

  @override
  String get shortcutRestoreAll => 'Restore all defaults';

  @override
  String get shortcutPrefix => 'Prefix key mode';

  @override
  String get shortcutPrefixHint =>
      'Press Ctrl+B, then the shortcut within 2 seconds. Esc cancels.';

  @override
  String get shortcutPreviousTab => 'Previous tab';

  @override
  String get hostExchangeTitle => 'Host configuration JSON';

  @override
  String get hostExchangeScope =>
      'Exports connection fields, groups, tags and jump routes only. Credentials, key references, probes and preferences are excluded. Import creates new entries; configure authentication separately. Unknown fields are rejected.';

  @override
  String get hostExchangeOpen => 'Open JSON file';

  @override
  String get hostExchangeExport => 'Export JSON file';

  @override
  String get hostExchangeJson => 'Paste Salp host JSON';

  @override
  String get hostExchangePreview => 'Validate and preview';

  @override
  String get hostExchangeApply => 'Apply as new entries';

  @override
  String get hostExchangeInvalid =>
      'Invalid Salp host JSON. Check version 1, required fields, ports, groups, tags and jump references. Remove unsupported or secret fields.';

  @override
  String get hostExchangeFailed =>
      'Operation failed. Check the file and vault access, then try again.';

  @override
  String get hostExchangeExported => 'Host configuration exported.';

  @override
  String get hostExchangeApplied =>
      'New entries saved. Configure authentication before connecting.';

  @override
  String hostExchangeCount(int hosts, int groups) {
    return 'Preview: $hosts hosts, $groups groups';
  }

  @override
  String hostExchangeJumps(int count) {
    return 'Jump references: $count';
  }

  @override
  String get filesTransferToSession => 'Copy to another session';

  @override
  String filesTransferConfirm(int count) {
    return 'Copy $count selected file(s) to the current directory of the session selected below. Source files are kept.';
  }

  @override
  String get filesTransferNoSessions =>
      'Open another SFTP session to choose a destination.';

  @override
  String get filesTransferContextChanged =>
      'The session or directory changed. Select the destination again or reopen this dialog.';

  @override
  String get filesTransferStart => 'Confirm copy';

  @override
  String get filesTransferRegularOnly =>
      'Only regular files can be copied between sessions.';

  @override
  String get alertsTitle => 'Server alerts';

  @override
  String get alertsIntro =>
      'Enable servers and delivery channels, then save. Threshold alerts use your existing server limits. History is local and keeps the latest 100 alerts.';

  @override
  String get alertsDesktop => 'Desktop notifications';

  @override
  String get alertsDesktopHelp =>
      'Requires system notification permission and an available desktop notifier.';

  @override
  String get alertsWebhook => 'Webhook';

  @override
  String get alertsWebhookHelp =>
      'When enabled, sends the server name, ID, alert message and time to your HTTPS endpoint.';

  @override
  String get alertsWebhookUrl => 'HTTPS webhook URL (stored encrypted)';

  @override
  String get alertsInvalidWebhook =>
      'Enter an HTTPS URL without embedded credentials or a fragment.';

  @override
  String get alertsCooldown => 'Minimum interval per server';

  @override
  String alertsSeconds(int seconds) {
    return '$seconds seconds';
  }

  @override
  String get alertsServers => 'Enabled servers';

  @override
  String get alertsNoServers => 'Add a server to enable threshold alerts.';

  @override
  String get alertsHistory => 'Delivery history';

  @override
  String get alertsClearHistory => 'Clear history';

  @override
  String get alertsEmptyHistory => 'No alerts yet.';

  @override
  String get alertsDisabled => 'Off';

  @override
  String get alertsPending => 'Sending';

  @override
  String get alertsSent => 'Sent';

  @override
  String get alertsFailed => 'Failed or interrupted';

  @override
  String get alertsSaveFailed =>
      'Could not save. Unlock the vault and reopen Alerts.';

  @override
  String get alertsSaved => 'Saved';

  @override
  String get alertsClose => 'Close';

  @override
  String get alertsSave => 'Save';

  @override
  String get auxMacroMode => 'Terminal macro';

  @override
  String get auxMacroSnippetMode => 'Plain snippet';

  @override
  String get auxMacroNotice =>
      'Compose locally here. Only this input is recorded after you start. Live terminals are never recorded. Editing keys are replayed; timing is not stored.';

  @override
  String get auxMacroStart => 'Start recording';

  @override
  String get auxMacroStop => 'Stop recording';

  @override
  String get auxMacroRecording => 'Recording local composition';

  @override
  String get auxMacroIdle => 'Recording stopped';

  @override
  String get auxMacroComposer => 'Local composition input';

  @override
  String get auxMacroAdd => 'Append text';

  @override
  String get auxMacroClear => 'Clear macro';

  @override
  String get auxMacroPreview => 'Recorded input preview';

  @override
  String get auxMacroEmpty => 'No input composed yet';

  @override
  String get auxMacroPlay => 'Preview playback…';

  @override
  String get auxMacroConfirmTitle => 'Confirm terminal macro playback';

  @override
  String get auxMacroConfirmNote =>
      'This sends the input below, including editing keys, to the current session. Enter can execute commands. Check the terminal cursor and prompt before confirming. No Enter is appended.';

  @override
  String get auxMacroConfirm => 'Send macro';

  @override
  String get auxMacroLimit =>
      'Macro input is limited to 64 KiB. Stop recording and clear or shorten it.';

  @override
  String get auxMacroEnter => 'Enter';

  @override
  String get auxMacroTab => 'Tab';

  @override
  String get auxMacroBackspace => 'Backspace';

  @override
  String get auxMacroLeft => 'Left';

  @override
  String get auxMacroRight => 'Right';

  @override
  String get remoteFilesTitle => 'Remote files';

  @override
  String get remoteFilesConnectHint =>
      'Browse FTP, WebDAV or SMB independently of terminal sessions. Requires curl for FTP/WebDAV, or smbclient on POSIX for SMB. Credentials are kept only for this connection.';

  @override
  String get remoteFilesProtocol => 'Protocol';

  @override
  String get remoteFilesEndpoint => 'Server URL (no credentials)';

  @override
  String get remoteFilesUsername => 'Username';

  @override
  String get remoteFilesPassword => 'Password';

  @override
  String get remoteFilesConnect => 'Connect';

  @override
  String get remoteFilesDisconnect => 'Disconnect';

  @override
  String get remoteFilesUp => 'Parent';

  @override
  String get remoteFilesRefresh => 'Refresh';

  @override
  String get remoteFilesUpload => 'Upload';

  @override
  String get remoteFilesDownload => 'Download';

  @override
  String get remoteFilesNewFolder => 'New folder';

  @override
  String get remoteFilesRename => 'Rename';

  @override
  String get remoteFilesDelete => 'Delete';

  @override
  String get remoteFilesCancel => 'Cancel';

  @override
  String get remoteFilesConfirm => 'Confirm';

  @override
  String get remoteFilesName => 'Name';

  @override
  String get remoteFilesEmpty => 'This folder is empty.';

  @override
  String get remoteFilesFolder => 'Folder';

  @override
  String get remoteFilesFile => 'File';

  @override
  String get remoteFilesOpen => 'Open folder';

  @override
  String get remoteFilesInvalidConnection =>
      'Enter a valid server URL with no embedded credentials, query or fragment. SMB requires a share and the default port. Usernames cannot contain colons; credentials cannot contain control characters.';

  @override
  String get remoteFilesInvalidName =>
      'Use a single name without slashes, quotes, semicolons, wildcards or control characters.';

  @override
  String get remoteFilesInvalidListing =>
      'The server did not return a supported directory listing (FTP requires MLSD).';

  @override
  String get remoteFilesNameExists =>
      'That name already exists in this folder.';

  @override
  String get remoteFilesOperationFailed =>
      'The operation failed. Check the connection, permissions and local file, then retry.';

  @override
  String get remoteFilesPartialDelete =>
      'Some items could not be deleted. Refresh the folder before retrying.';

  @override
  String remoteFilesBytes(int size) {
    return '$size bytes';
  }

  @override
  String remoteFilesTransferred(String name) {
    return 'Transfer completed: $name';
  }

  @override
  String remoteFilesDeletePrompt(String name) {
    return 'Delete “$name” from the remote server? WebDAV may also delete all folder contents. FTP and SMB only delete empty folders. This cannot be undone.';
  }

  @override
  String remoteFilesUploadPrompt(String name) {
    return 'Upload “$name”? An existing remote file with this name may be overwritten.';
  }

  @override
  String remoteFilesOverwritePrompt(String name) {
    return 'Replace the existing local file “$name”?';
  }

  @override
  String remoteFilesToolMissing(String tool) {
    return 'Cannot run $tool. Install this client locally and ensure it is on PATH.';
  }

  @override
  String remoteFilesCommandFailed(String tool, int code) {
    return '$tool failed (exit $code). Check authentication, permissions and server support.';
  }

  @override
  String get filesTrash => 'Folder trash';

  @override
  String get filesMoveToTrash => 'Move to trash';

  @override
  String get filesTrashConfirm => 'Move this item to recoverable trash?';

  @override
  String get filesTrashHint =>
      'Items stay in .salp-trash in this remote folder. Restore here or choose a new name. Moves must be supported by the server; failures never delete the source.';

  @override
  String get filesTrashEmpty => 'This folder’s trash is empty.';

  @override
  String get filesTrashRestore => 'Restore';

  @override
  String get filesTrashRestoreAs => 'Restore as…';

  @override
  String get filesTrashConflict =>
      'That name already exists. Use Restore as… to choose another name.';

  @override
  String get filesTrashUnsafe =>
      'Trash requires private directories, without symbolic links. The trash folder itself cannot be moved to trash.';

  @override
  String get filesTrashFailed =>
      'Trash operation failed. Refresh to check the remote state; no permanent deletion was attempted.';

  @override
  String get filesDeletePermanently => 'Delete permanently';

  @override
  String get mediaPreviewEmpty => 'This file is empty.';

  @override
  String get mediaPreviewTooLarge =>
      'Media preview is limited to 32 MiB. Use a local application for larger files.';

  @override
  String get mediaPreviewUnsupported =>
      'This file type does not support media preview.';

  @override
  String get mediaPreviewUnavailable =>
      'Preview tools are unavailable. Linux requires /usr/bin/pdftoppm for PDF and /usr/bin/ffplay for media. macOS uses Quick Look. This preview is unavailable on other platforms.';

  @override
  String get mediaPreviewFailed =>
      'Could not preview this file or page. The format may be invalid, or this PDF page may not exist.';

  @override
  String get mediaPreviewLoading => 'Preparing preview';

  @override
  String get mediaPreviewNativeHint =>
      'Open in a native preview window. Audio plays through the system output. Closing this dialog stops playback and removes the temporary file.';

  @override
  String get mediaPreviewPrevious => 'Previous page';

  @override
  String get mediaPreviewNext => 'Next page';

  @override
  String mediaPreviewPage(int page) {
    return 'Page $page';
  }

  @override
  String get mediaPreviewStop => 'Stop';

  @override
  String get mediaPreviewOpen => 'Open preview';

  @override
  String get taskCenterTitle => 'Tasks center';

  @override
  String get taskCenterSearch => 'Filter by file or session';

  @override
  String get taskCenterAll => 'All';

  @override
  String get taskCenterEmpty => 'No transfers in open sessions.';

  @override
  String get taskCenterNoMatches => 'No transfers match the filters.';

  @override
  String get taskCenterActiveProgress => 'Active transfers';

  @override
  String get taskCenterJump => 'Go to session';

  @override
  String get taskCenterCancelling => 'Cancelling…';

  @override
  String get taskCenterCancelTitle => 'Cancel transfer?';

  @override
  String taskCenterCancelBody(String name, String session) {
    return 'Cancel “$name” in session “$session”?';
  }
}
