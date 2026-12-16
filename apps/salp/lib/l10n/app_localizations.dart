// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @codeEditor.
  ///
  /// In en, this message translates to:
  /// **'Code editor'**
  String get codeEditor;

  /// No description provided for @codeFind.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get codeFind;

  /// No description provided for @codeReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace with'**
  String get codeReplace;

  /// No description provided for @codeAll.
  ///
  /// In en, this message translates to:
  /// **'Replace all'**
  String get codeAll;

  /// No description provided for @codeIndent.
  ///
  /// In en, this message translates to:
  /// **'Indent'**
  String get codeIndent;

  /// No description provided for @codeUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get codeUndo;

  /// No description provided for @codeRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get codeRedo;

  /// No description provided for @codeNext.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get codeNext;

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'salp'**
  String get appName;

  /// No description provided for @filesAssociations.
  ///
  /// In en, this message translates to:
  /// **'File associations'**
  String get filesAssociations;

  /// No description provided for @filesAssociationsNote.
  ///
  /// In en, this message translates to:
  /// **'Choose a local application for each file extension. Double-click or Open uses the association; unmatched files keep the text preview. Remote files are downloaded to the local folder first. Changes in another application are not uploaded automatically. These settings stay on this device.'**
  String get filesAssociationsNote;

  /// No description provided for @filesAssociationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No associations yet. Add one to open files in your preferred application.'**
  String get filesAssociationsEmpty;

  /// No description provided for @filesAssociationAdd.
  ///
  /// In en, this message translates to:
  /// **'Application association'**
  String get filesAssociationAdd;

  /// No description provided for @filesAssociationExtension.
  ///
  /// In en, this message translates to:
  /// **'File extension'**
  String get filesAssociationExtension;

  /// No description provided for @filesAssociationApplication.
  ///
  /// In en, this message translates to:
  /// **'Application executable'**
  String get filesAssociationApplication;

  /// No description provided for @filesAssociationChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose application executable'**
  String get filesAssociationChoose;

  /// No description provided for @filesAssociationArguments.
  ///
  /// In en, this message translates to:
  /// **'Arguments · one per line'**
  String get filesAssociationArguments;

  /// No description provided for @filesAssociationArgumentsHint.
  ///
  /// In en, this message translates to:
  /// **'Use {file} on its own line for the file path, or leave it out to append the path. Spaces are preserved; do not add shell quotes. Compound extensions such as .tar.gz are supported.'**
  String filesAssociationArgumentsHint(String file);

  /// No description provided for @filesAssociationInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an extension such as .txt and an application executable. Use at most 64 arguments.'**
  String get filesAssociationInvalid;

  /// No description provided for @filesAssociationSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the association. Your input and previous settings are kept; try again.'**
  String get filesAssociationSaveFailed;

  /// No description provided for @filesAssociationOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the application. Check its path and arguments in File associations. The local file is kept; you can retry or use Text preview.'**
  String get filesAssociationOpenFailed;

  /// No description provided for @filesAssociationOpened.
  ///
  /// In en, this message translates to:
  /// **'Sent to the associated application'**
  String get filesAssociationOpened;

  /// No description provided for @filesAssociationDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading to the local folder before opening…'**
  String get filesAssociationDownloading;

  /// No description provided for @filesTextPreview.
  ///
  /// In en, this message translates to:
  /// **'Text preview'**
  String get filesTextPreview;

  /// No description provided for @appRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get appRetry;

  /// No description provided for @appOpeningVaultError.
  ///
  /// In en, this message translates to:
  /// **'Unable to open system secure storage or the local vault. Unlock the system keychain and try again; existing data is kept.'**
  String get appOpeningVaultError;

  /// No description provided for @appTemporaryFilesPending.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No temporary files need cleanup.} one{1 temporary file could not be cleaned up; reopen the app after restoring access to the target folder.} other{{count} temporary files could not be cleaned up; reopen the app after restoring access to the target folder.}}'**
  String appTemporaryFilesPending(num count);

  /// No description provided for @auxCommonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get auxCommonBack;

  /// No description provided for @auxCommonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get auxCommonCancel;

  /// No description provided for @auxCommonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get auxCommonClose;

  /// No description provided for @auxCommonConfirm.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get auxCommonConfirm;

  /// No description provided for @auxBackgroundTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom background'**
  String get auxBackgroundTitle;

  /// No description provided for @auxBackgroundDescription.
  ///
  /// In en, this message translates to:
  /// **'Images are stored on this device. Remote images are downloaded only when you apply them.'**
  String get auxBackgroundDescription;

  /// No description provided for @auxBackgroundChooseImage.
  ///
  /// In en, this message translates to:
  /// **'Choose local image'**
  String get auxBackgroundChooseImage;

  /// No description provided for @auxBackgroundRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove background'**
  String get auxBackgroundRemove;

  /// No description provided for @auxBackgroundUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Remote image URL'**
  String get auxBackgroundUrlLabel;

  /// No description provided for @auxBackgroundUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://…/image.png'**
  String get auxBackgroundUrlHint;

  /// No description provided for @auxBackgroundApplyUrl.
  ///
  /// In en, this message translates to:
  /// **'Apply remote image'**
  String get auxBackgroundApplyUrl;

  /// No description provided for @auxBackgroundLoading.
  ///
  /// In en, this message translates to:
  /// **'Reading and validating the image…'**
  String get auxBackgroundLoading;

  /// No description provided for @auxBackgroundUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'The background was not updated; the previous image was kept.'**
  String get auxBackgroundUpdateFailed;

  /// No description provided for @auxBackgroundPreview.
  ///
  /// In en, this message translates to:
  /// **'Background preview · Terminal 0123456789'**
  String get auxBackgroundPreview;

  /// No description provided for @auxBackgroundOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity {percent}%'**
  String auxBackgroundOpacity(int percent);

  /// No description provided for @auxBackgroundBlur.
  ///
  /// In en, this message translates to:
  /// **'Blur {px} px'**
  String auxBackgroundBlur(int px);

  /// No description provided for @auxBackgroundScopeLabel.
  ///
  /// In en, this message translates to:
  /// **'Apply to'**
  String get auxBackgroundScopeLabel;

  /// No description provided for @auxBackgroundScopeWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get auxBackgroundScopeWorkspace;

  /// No description provided for @auxBackgroundScopeTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get auxBackgroundScopeTerminal;

  /// No description provided for @auxBackgroundScopeBoth.
  ///
  /// In en, this message translates to:
  /// **'Workspace and terminal'**
  String get auxBackgroundScopeBoth;

  /// No description provided for @auxBackgroundFitLabel.
  ///
  /// In en, this message translates to:
  /// **'Display mode'**
  String get auxBackgroundFitLabel;

  /// No description provided for @auxBackgroundFitCover.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get auxBackgroundFitCover;

  /// No description provided for @auxBackgroundFitContain.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get auxBackgroundFitContain;

  /// No description provided for @auxBackgroundFitTile.
  ///
  /// In en, this message translates to:
  /// **'Tile'**
  String get auxBackgroundFitTile;

  /// No description provided for @auxFontTitleTerminal.
  ///
  /// In en, this message translates to:
  /// **'Choose terminal font'**
  String get auxFontTitleTerminal;

  /// No description provided for @auxFontTitleUi.
  ///
  /// In en, this message translates to:
  /// **'Choose interface font'**
  String get auxFontTitleUi;

  /// No description provided for @auxFontSearchLabel.
  ///
  /// In en, this message translates to:
  /// **'Search system fonts'**
  String get auxFontSearchLabel;

  /// No description provided for @auxFontShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all fonts'**
  String get auxFontShowAll;

  /// No description provided for @auxFontShowAllHint.
  ///
  /// In en, this message translates to:
  /// **'Only confirmed monospace fonts are listed by default'**
  String get auxFontShowAllHint;

  /// No description provided for @auxFontLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading fonts…'**
  String get auxFontLoading;

  /// No description provided for @auxFontReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read system fonts. Try again.'**
  String get auxFontReadFailed;

  /// No description provided for @auxFontLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'The font could not be loaded; the previous choice was kept.'**
  String get auxFontLoadFailed;

  /// No description provided for @auxFontSystemDefault.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get auxFontSystemDefault;

  /// No description provided for @auxFontReading.
  ///
  /// In en, this message translates to:
  /// **'Reading system fonts…'**
  String get auxFontReading;

  /// No description provided for @auxFontCurrentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'{family} · currently unavailable'**
  String auxFontCurrentUnavailable(String family);

  /// No description provided for @auxFontFallback.
  ///
  /// In en, this message translates to:
  /// **'Falls back to a system font'**
  String get auxFontFallback;

  /// No description provided for @auxFontMonospaceHint.
  ///
  /// In en, this message translates to:
  /// **'Monospace · Aa 中文 0123456789'**
  String get auxFontMonospaceHint;

  /// No description provided for @auxFontProportionalHint.
  ///
  /// In en, this message translates to:
  /// **'Aa 中文 0123456789'**
  String get auxFontProportionalHint;

  /// No description provided for @auxFontRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh list'**
  String get auxFontRefresh;

  /// No description provided for @auxHighlightTitleGlobal.
  ///
  /// In en, this message translates to:
  /// **'Terminal rule highlighting'**
  String get auxHighlightTitleGlobal;

  /// No description provided for @auxHighlightTitleHost.
  ///
  /// In en, this message translates to:
  /// **'Highlighting rules for this host'**
  String get auxHighlightTitleHost;

  /// No description provided for @auxHighlightInherit.
  ///
  /// In en, this message translates to:
  /// **'Inherit global rules'**
  String get auxHighlightInherit;

  /// No description provided for @auxHighlightInheritHint.
  ///
  /// In en, this message translates to:
  /// **'The preview uses the global rules; turn off inheritance to save host-specific rules.'**
  String get auxHighlightInheritHint;

  /// No description provided for @auxHighlightEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable rule highlighting'**
  String get auxHighlightEnable;

  /// No description provided for @auxHighlightEnableHint.
  ///
  /// In en, this message translates to:
  /// **'Keeps explicit ANSI colors from programs and only changes the display'**
  String get auxHighlightEnableHint;

  /// No description provided for @auxHighlightOrderInfo.
  ///
  /// In en, this message translates to:
  /// **'Rules match in list order and the first match wins. Regular expressions run in a separate task; a timeout only disables highlighting for the current session.'**
  String get auxHighlightOrderInfo;

  /// No description provided for @auxHighlightRuleLimit.
  ///
  /// In en, this message translates to:
  /// **'At most 64 rules'**
  String get auxHighlightRuleLimit;

  /// No description provided for @auxHighlightInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid rule'**
  String get auxHighlightInvalid;

  /// No description provided for @auxHighlightSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed or authorization expired'**
  String get auxHighlightSaveFailed;

  /// No description provided for @auxHighlightRegex.
  ///
  /// In en, this message translates to:
  /// **'Regex'**
  String get auxHighlightRegex;

  /// No description provided for @auxHighlightLiteral.
  ///
  /// In en, this message translates to:
  /// **'Literal'**
  String get auxHighlightLiteral;

  /// No description provided for @auxHighlightWholeLine.
  ///
  /// In en, this message translates to:
  /// **'Whole line'**
  String get auxHighlightWholeLine;

  /// No description provided for @auxHighlightSegment.
  ///
  /// In en, this message translates to:
  /// **'Match only'**
  String get auxHighlightSegment;

  /// No description provided for @auxHighlightRaise.
  ///
  /// In en, this message translates to:
  /// **'Raise priority'**
  String get auxHighlightRaise;

  /// No description provided for @auxHighlightDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete rule'**
  String get auxHighlightDelete;

  /// No description provided for @auxHighlightPatternLabel.
  ///
  /// In en, this message translates to:
  /// **'Text or regular expression'**
  String get auxHighlightPatternLabel;

  /// No description provided for @auxHighlightRegexExpression.
  ///
  /// In en, this message translates to:
  /// **'Regular expression'**
  String get auxHighlightRegexExpression;

  /// No description provided for @auxHighlightWholeLineToggle.
  ///
  /// In en, this message translates to:
  /// **'Highlight whole line'**
  String get auxHighlightWholeLineToggle;

  /// No description provided for @auxHighlightColorRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get auxHighlightColorRed;

  /// No description provided for @auxHighlightColorYellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get auxHighlightColorYellow;

  /// No description provided for @auxHighlightColorTeal.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get auxHighlightColorTeal;

  /// No description provided for @auxHighlightColorBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get auxHighlightColorBlue;

  /// No description provided for @auxHighlightColorPurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get auxHighlightColorPurple;

  /// No description provided for @auxHighlightAddPreview.
  ///
  /// In en, this message translates to:
  /// **'Add and preview'**
  String get auxHighlightAddPreview;

  /// No description provided for @auxHighlightSave.
  ///
  /// In en, this message translates to:
  /// **'Save rules'**
  String get auxHighlightSave;

  /// No description provided for @auxHighlightBuiltinTitle.
  ///
  /// In en, this message translates to:
  /// **'Built-in categories'**
  String get auxHighlightBuiltinTitle;

  /// No description provided for @auxHighlightBuiltinGeneral.
  ///
  /// In en, this message translates to:
  /// **'General rules'**
  String get auxHighlightBuiltinGeneral;

  /// No description provided for @auxHighlightBuiltinSpecialized.
  ///
  /// In en, this message translates to:
  /// **'Command-output only'**
  String get auxHighlightBuiltinSpecialized;

  /// No description provided for @auxHighlightBuiltinRegex.
  ///
  /// In en, this message translates to:
  /// **'Regex'**
  String get auxHighlightBuiltinRegex;

  /// No description provided for @auxHighlightBuiltinLiteralWords.
  ///
  /// In en, this message translates to:
  /// **'Literal words'**
  String get auxHighlightBuiltinLiteralWords;

  /// No description provided for @auxHighlightBuiltinStructured.
  ///
  /// In en, this message translates to:
  /// **'Structured'**
  String get auxHighlightBuiltinStructured;

  /// No description provided for @auxHighlightBuiltinStructuredHint.
  ///
  /// In en, this message translates to:
  /// **'Colour source for the structured line parser; applied to recognised command output and prompt input.'**
  String get auxHighlightBuiltinStructuredHint;

  /// No description provided for @auxHighlightBuiltinSpecializedHint.
  ///
  /// In en, this message translates to:
  /// **'Colour source for command-output role parsing; it does not match text on its own.'**
  String get auxHighlightBuiltinSpecializedHint;

  /// No description provided for @auxHighlightBuiltinHostHint.
  ///
  /// In en, this message translates to:
  /// **'Built-in categories use the global settings; per-host rules only replace custom rules.'**
  String get auxHighlightBuiltinHostHint;

  /// No description provided for @auxImportIncludeLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Include is currently supported only for local file directories'**
  String get auxImportIncludeLocalOnly;

  /// No description provided for @auxImportChooseScopeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not choose the folder, or authorization expired'**
  String get auxImportChooseScopeFailed;

  /// No description provided for @auxImportWindowClosed.
  ///
  /// In en, this message translates to:
  /// **'The window was closed'**
  String get auxImportWindowClosed;

  /// No description provided for @auxImportIncludeLocalFile.
  ///
  /// In en, this message translates to:
  /// **'Include supports local files only'**
  String get auxImportIncludeLocalFile;

  /// No description provided for @auxImportReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Reading or parsing failed; existing configuration was not changed'**
  String get auxImportReadFailed;

  /// No description provided for @auxImportCommitFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed; existing configuration was kept'**
  String get auxImportCommitFailed;

  /// No description provided for @auxImportConflictSuffix.
  ///
  /// In en, this message translates to:
  /// **' (imported)'**
  String get auxImportConflictSuffix;

  /// No description provided for @auxImportBackToHosts.
  ///
  /// In en, this message translates to:
  /// **'Back to hosts'**
  String get auxImportBackToHosts;

  /// No description provided for @auxImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import host configuration'**
  String get auxImportTitle;

  /// No description provided for @auxImportChooseIncludeDir.
  ///
  /// In en, this message translates to:
  /// **'Choose allowed Include folder (optional)'**
  String get auxImportChooseIncludeDir;

  /// No description provided for @auxImportAllowedDir.
  ///
  /// In en, this message translates to:
  /// **'Allowed folder: {path}'**
  String auxImportAllowedDir(String path);

  /// No description provided for @auxImportIncludeInfo.
  ///
  /// In en, this message translates to:
  /// **'Only the top-level Include in the file is expanded; relative paths and ~/ are rooted at the chosen folder. Choose the .ssh folder for a normal user configuration. Conditional Include, escaping paths, or loops stop the preview.'**
  String get auxImportIncludeInfo;

  /// No description provided for @auxImportChooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose configuration file'**
  String get auxImportChooseFile;

  /// No description provided for @auxImportInfo.
  ///
  /// In en, this message translates to:
  /// **'Only the host fields shown in the preview are imported. Passwords and private keys are not read automatically; hosts with the same name are both kept.'**
  String get auxImportInfo;

  /// No description provided for @auxImportNyaTermInfo.
  ///
  /// In en, this message translates to:
  /// **'Supports SSH/Telnet hosts from NyaTerm version 1 JSON and encrypted .nya backups. Encrypted backups ask for the file password; readable host and credential references are mapped to the new hosts. OTP, certificates, proxies, extra accounts and unresolved references are skipped with warnings. Existing hosts and credentials are not overwritten.'**
  String get auxImportNyaTermInfo;

  /// No description provided for @auxImportWindTermInfo.
  ///
  /// In en, this message translates to:
  /// **'Supports SSH/Telnet hosts from WindTerm user.sessions. Encrypted login information and credential references must be configured manually.'**
  String get auxImportWindTermInfo;

  /// No description provided for @auxImportHostsReady.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No hosts to import} one{1 host can be imported} other{{count} hosts can be imported}}'**
  String auxImportHostsReady(int count);

  /// No description provided for @auxImportWarnings.
  ///
  /// In en, this message translates to:
  /// **'{count} items were not imported or need confirmation'**
  String auxImportWarnings(int count);

  /// No description provided for @auxImportHostSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{protocol} · {target} · jumps: {jumps}'**
  String auxImportHostSubtitle(String protocol, String target, int jumps);

  /// No description provided for @auxImportImporting.
  ///
  /// In en, this message translates to:
  /// **'Importing…'**
  String get auxImportImporting;

  /// No description provided for @auxImportCommit.
  ///
  /// In en, this message translates to:
  /// **'Import previewed hosts'**
  String get auxImportCommit;

  /// No description provided for @auxLogsTitle.
  ///
  /// In en, this message translates to:
  /// **'Terminal logging settings'**
  String get auxLogsTitle;

  /// No description provided for @auxLogsIntro.
  ///
  /// In en, this message translates to:
  /// **'New connections are recorded automatically by default. Settings and regex rules are stored locally in the encrypted vault and never synchronized. Redaction rules apply to logs opened next time and do not modify existing logs. Retention and per-host size cleanup apply immediately; active logs can be cleaned up after they stop.'**
  String get auxLogsIntro;

  /// No description provided for @auxLogsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Automatically record session logs'**
  String get auxLogsEnabled;

  /// No description provided for @auxLogsEnabledHelp.
  ///
  /// In en, this message translates to:
  /// **'Recording starts after a new connection is established. When off, new connections are not recorded automatically; you can still start logging manually from the session tools menu.'**
  String get auxLogsEnabledHelp;

  /// No description provided for @auxLogsRetention.
  ///
  /// In en, this message translates to:
  /// **'Retention'**
  String get auxLogsRetention;

  /// No description provided for @auxLogsDays.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String auxLogsDays(int days);

  /// No description provided for @auxLogsMaxTotal.
  ///
  /// In en, this message translates to:
  /// **'Log limit per host'**
  String get auxLogsMaxTotal;

  /// No description provided for @auxLogsRedact.
  ///
  /// In en, this message translates to:
  /// **'Redact with regex rules'**
  String get auxLogsRedact;

  /// No description provided for @auxLogsSecretsLabel.
  ///
  /// In en, this message translates to:
  /// **'Redaction regex rules (one per line)'**
  String get auxLogsSecretsLabel;

  /// No description provided for @auxLogsSecretsHelp.
  ///
  /// In en, this message translates to:
  /// **'Up to 32 rules, 256 characters each; each must compile and must not match an empty string. Matches do not span lines; unmatched content is still recorded.'**
  String get auxLogsSecretsHelp;

  /// No description provided for @auxLogsRedactNote.
  ///
  /// In en, this message translates to:
  /// **'Each match is replaced by a random <…> string; the original length is not preserved. Matches do not span lines; a line over 4096 characters is matched in segments, so a match split across segments can be missed. Redaction affects logs only and does not change the terminal display.'**
  String get auxLogsRedactNote;

  /// No description provided for @auxLogsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Saving or cleanup failed; check the logging settings'**
  String get auxLogsSaveFailed;

  /// No description provided for @auxLogsSave.
  ///
  /// In en, this message translates to:
  /// **'Save settings'**
  String get auxLogsSave;

  /// No description provided for @auxQuickSwitchTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick switch'**
  String get auxQuickSwitchTitle;

  /// No description provided for @auxQuickSwitchClose.
  ///
  /// In en, this message translates to:
  /// **'Close quick switch'**
  String get auxQuickSwitchClose;

  /// No description provided for @auxQuickSwitchSearch.
  ///
  /// In en, this message translates to:
  /// **'Search sessions, hosts, or actions'**
  String get auxQuickSwitchSearch;

  /// No description provided for @auxQuickSwitchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches. Try a name, address, or group.'**
  String get auxQuickSwitchNoMatches;

  /// No description provided for @auxQuickSwitchFooter.
  ///
  /// In en, this message translates to:
  /// **'↑ ↓ select · Enter open · Esc close'**
  String get auxQuickSwitchFooter;

  /// No description provided for @auxSensitivePasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Current master password'**
  String get auxSensitivePasswordLabel;

  /// No description provided for @auxSensitivePolicyChanged.
  ///
  /// In en, this message translates to:
  /// **'Protection settings changed'**
  String get auxSensitivePolicyChanged;

  /// No description provided for @auxSensitiveAuthFailed.
  ///
  /// In en, this message translates to:
  /// **'The master password is incorrect or authorization expired. Try again.'**
  String get auxSensitiveAuthFailed;

  /// No description provided for @auxSensitiveVerifyChange.
  ///
  /// In en, this message translates to:
  /// **'Verify the current master password to change reauthentication'**
  String get auxSensitiveVerifyChange;

  /// No description provided for @auxSensitiveChangeFailed.
  ///
  /// In en, this message translates to:
  /// **'Protection was not changed. Check the current master password or reopen settings.'**
  String get auxSensitiveChangeFailed;

  /// No description provided for @auxSensitiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Sensitive action reauthentication'**
  String get auxSensitiveTitle;

  /// No description provided for @auxSensitiveIntro.
  ///
  /// In en, this message translates to:
  /// **'Every action is enabled by default and takes effect after a master password is set. Changing a switch requires the current master password. Turning one off only skips that reauthentication; the vault and logs stay encrypted, and app locking and sync verification still apply. Normal connections do not add a master password prompt.'**
  String get auxSensitiveIntro;

  /// No description provided for @auxSensitiveNeedMaster.
  ///
  /// In en, this message translates to:
  /// **'Return to settings and create a master password first; purely local use can continue without one.'**
  String get auxSensitiveNeedMaster;

  /// No description provided for @auxSerialTitle.
  ///
  /// In en, this message translates to:
  /// **'Serial terminal'**
  String get auxSerialTitle;

  /// No description provided for @auxSerialIntro.
  ///
  /// In en, this message translates to:
  /// **'Profiles are stored on this device only and device paths are not synchronized. Load a profile, then open the serial connection.'**
  String get auxSerialIntro;

  /// No description provided for @auxSerialLoad.
  ///
  /// In en, this message translates to:
  /// **'Load: {name}'**
  String auxSerialLoad(String name);

  /// No description provided for @auxSerialDeleteProfile.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}'**
  String auxSerialDeleteProfile(String name);

  /// No description provided for @auxSerialProfileName.
  ///
  /// In en, this message translates to:
  /// **'Profile name'**
  String get auxSerialProfileName;

  /// No description provided for @auxSerialSaveProfile.
  ///
  /// In en, this message translates to:
  /// **'Save current profile'**
  String get auxSerialSaveProfile;

  /// No description provided for @auxSerialChooseDevice.
  ///
  /// In en, this message translates to:
  /// **'Choose a device or enter its path'**
  String get auxSerialChooseDevice;

  /// No description provided for @auxSerialRefreshDevices.
  ///
  /// In en, this message translates to:
  /// **'Refresh devices'**
  String get auxSerialRefreshDevices;

  /// No description provided for @auxSerialDevicePath.
  ///
  /// In en, this message translates to:
  /// **'Device path'**
  String get auxSerialDevicePath;

  /// No description provided for @auxSerialDeviceHint.
  ///
  /// In en, this message translates to:
  /// **'/dev/ttyUSB0 or COM3'**
  String get auxSerialDeviceHint;

  /// No description provided for @auxSerialBaud.
  ///
  /// In en, this message translates to:
  /// **'Baud rate'**
  String get auxSerialBaud;

  /// No description provided for @auxSerialDataBits.
  ///
  /// In en, this message translates to:
  /// **'Data bits'**
  String get auxSerialDataBits;

  /// No description provided for @auxSerialStopBits.
  ///
  /// In en, this message translates to:
  /// **'Stop bits'**
  String get auxSerialStopBits;

  /// No description provided for @auxSerialParity.
  ///
  /// In en, this message translates to:
  /// **'Parity'**
  String get auxSerialParity;

  /// No description provided for @auxSerialFlow.
  ///
  /// In en, this message translates to:
  /// **'Flow control'**
  String get auxSerialFlow;

  /// No description provided for @auxSerialNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get auxSerialNone;

  /// No description provided for @auxSerialOdd.
  ///
  /// In en, this message translates to:
  /// **'Odd'**
  String get auxSerialOdd;

  /// No description provided for @auxSerialEven.
  ///
  /// In en, this message translates to:
  /// **'Even'**
  String get auxSerialEven;

  /// No description provided for @auxSerialMark.
  ///
  /// In en, this message translates to:
  /// **'Mark'**
  String get auxSerialMark;

  /// No description provided for @auxSerialSpace.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get auxSerialSpace;

  /// No description provided for @auxSerialLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'The profile could not be read, or authorization expired'**
  String get auxSerialLoadFailed;

  /// No description provided for @auxSerialReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace serial profile?'**
  String get auxSerialReplaceTitle;

  /// No description provided for @auxSerialReplaceBody.
  ///
  /// In en, this message translates to:
  /// **'This replaces the parameters saved on this device for “{name}”.'**
  String auxSerialReplaceBody(String name);

  /// No description provided for @auxSerialSaved.
  ///
  /// In en, this message translates to:
  /// **'Profile saved'**
  String get auxSerialSaved;

  /// No description provided for @auxSerialSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed or authorization expired'**
  String get auxSerialSaveFailed;

  /// No description provided for @auxSerialDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete serial profile?'**
  String get auxSerialDeleteTitle;

  /// No description provided for @auxSerialDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Delete the local profile “{name}”.'**
  String auxSerialDeleteBody(String name);

  /// No description provided for @auxSerialDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Delete failed or authorization expired'**
  String get auxSerialDeleteFailed;

  /// No description provided for @auxSerialOpen.
  ///
  /// In en, this message translates to:
  /// **'Open serial port'**
  String get auxSerialOpen;

  /// No description provided for @auxSerialInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter valid serial parameters and confirm the app is unlocked'**
  String get auxSerialInvalid;

  /// No description provided for @auxServerStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Server status'**
  String get auxServerStatusTitle;

  /// No description provided for @auxServerStatusConnectingProbe.
  ///
  /// In en, this message translates to:
  /// **'Establishing sampling channel…'**
  String get auxServerStatusConnectingProbe;

  /// No description provided for @auxServerStatusDisconnectedPaused.
  ///
  /// In en, this message translates to:
  /// **'The connection is closed; the status panel is paused'**
  String get auxServerStatusDisconnectedPaused;

  /// No description provided for @auxServerStatusUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Server status is not supported for this session (SSH/Mosh only)'**
  String get auxServerStatusUnsupported;

  /// No description provided for @auxServerStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Panel paused'**
  String get auxServerStatusPaused;

  /// No description provided for @auxServerStatusDisconnected.
  ///
  /// In en, this message translates to:
  /// **'The connection is closed'**
  String get auxServerStatusDisconnected;

  /// No description provided for @auxServerStatusMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get auxServerStatusMemory;

  /// No description provided for @auxServerStatusUptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime {uptime}'**
  String auxServerStatusUptime(String uptime);

  /// No description provided for @auxServerStatusLoading.
  ///
  /// In en, this message translates to:
  /// **'Collecting…'**
  String get auxServerStatusLoading;

  /// No description provided for @auxServerStatusProcessCount.
  ///
  /// In en, this message translates to:
  /// **'{count} items · up to 50 rows'**
  String auxServerStatusProcessCount(int count);

  /// No description provided for @auxServerStatusCollapsed.
  ///
  /// In en, this message translates to:
  /// **'Collapsed by default · collect after expanding'**
  String get auxServerStatusCollapsed;

  /// No description provided for @auxServerStatusProcesses.
  ///
  /// In en, this message translates to:
  /// **'Processes'**
  String get auxServerStatusProcesses;

  /// No description provided for @auxServerStatusNoProcesses.
  ///
  /// In en, this message translates to:
  /// **'No processes to show'**
  String get auxServerStatusNoProcesses;

  /// No description provided for @auxServerStatusExpandProcesses.
  ///
  /// In en, this message translates to:
  /// **'Expand to read the process list'**
  String get auxServerStatusExpandProcesses;

  /// No description provided for @auxServerStatusDockerCount.
  ///
  /// In en, this message translates to:
  /// **'{count} containers · up to 50 rows'**
  String auxServerStatusDockerCount(int count);

  /// No description provided for @auxServerStatusNoContainers.
  ///
  /// In en, this message translates to:
  /// **'No running containers'**
  String get auxServerStatusNoContainers;

  /// No description provided for @auxServerStatusExpandContainers.
  ///
  /// In en, this message translates to:
  /// **'Expand to read the container list'**
  String get auxServerStatusExpandContainers;

  /// No description provided for @auxServerStatusRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get auxServerStatusRetry;

  /// No description provided for @auxSnippetsSessionChanged.
  ///
  /// In en, this message translates to:
  /// **'The session changed'**
  String get auxSnippetsSessionChanged;

  /// No description provided for @auxSnippetsInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a name; a snippet cannot exceed 64 KiB'**
  String get auxSnippetsInvalid;

  /// No description provided for @auxSnippetsDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get auxSnippetsDeleted;

  /// No description provided for @auxSnippetsSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get auxSnippetsSaved;

  /// No description provided for @auxSnippetsFailed.
  ///
  /// In en, this message translates to:
  /// **'The action did not complete. Check the content or reopen snippets.'**
  String get auxSnippetsFailed;

  /// No description provided for @auxSnippetsNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get auxSnippetsNotConnected;

  /// No description provided for @auxSnippetsSessionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The session is unavailable. Reconnect before opening snippets.'**
  String get auxSnippetsSessionUnavailable;

  /// No description provided for @auxSnippetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Command snippets'**
  String get auxSnippetsTitle;

  /// No description provided for @auxSnippetsSearch.
  ///
  /// In en, this message translates to:
  /// **'Search groups or names'**
  String get auxSnippetsSearch;

  /// No description provided for @auxSnippetsAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get auxSnippetsAll;

  /// No description provided for @auxSnippetsUngrouped.
  ///
  /// In en, this message translates to:
  /// **'Ungrouped'**
  String get auxSnippetsUngrouped;

  /// No description provided for @auxSnippetsNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group / name'**
  String get auxSnippetsNameLabel;

  /// No description provided for @auxSnippetsNameHint.
  ///
  /// In en, this message translates to:
  /// **'Maintenance / check disk'**
  String get auxSnippetsNameHint;

  /// No description provided for @auxSnippetsBodyLabel.
  ///
  /// In en, this message translates to:
  /// **'Preview and edit before sending'**
  String get auxSnippetsBodyLabel;

  /// No description provided for @auxSnippetsNote.
  ///
  /// In en, this message translates to:
  /// **'Pasting sends the currently visible content; if a snippet contains line breaks, the remote side may execute immediately. No carriage return is appended.'**
  String get auxSnippetsNote;

  /// No description provided for @auxSnippetsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get auxSnippetsDelete;

  /// No description provided for @auxSnippetsSave.
  ///
  /// In en, this message translates to:
  /// **'Save snippet'**
  String get auxSnippetsSave;

  /// No description provided for @auxSnippetsPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste into current session'**
  String get auxSnippetsPaste;

  /// No description provided for @auxSplitDragLabel.
  ///
  /// In en, this message translates to:
  /// **'Drag to resize the split'**
  String get auxSplitDragLabel;

  /// No description provided for @auxSyncTitle.
  ///
  /// In en, this message translates to:
  /// **'WebDAV encrypted sync'**
  String get auxSyncTitle;

  /// No description provided for @auxSyncDescription.
  ///
  /// In en, this message translates to:
  /// **'Synchronizes hosts, groups, passwords, private keys, and snippets. Appearance preferences and host key trust stay on this device.'**
  String get auxSyncDescription;

  /// No description provided for @auxSyncUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'HTTPS file address'**
  String get auxSyncUrlLabel;

  /// No description provided for @auxSyncUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://example.com/dav/salp.vault'**
  String get auxSyncUrlHint;

  /// No description provided for @auxSyncUrlInfo.
  ///
  /// In en, this message translates to:
  /// **'Enter a sync address inside an existing folder; the app creates an adjacent encrypted version folder. Existing old files are left untouched, so upgrade every device first.'**
  String get auxSyncUrlInfo;

  /// No description provided for @auxSyncUsernameLabel.
  ///
  /// In en, this message translates to:
  /// **'WebDAV username'**
  String get auxSyncUsernameLabel;

  /// No description provided for @auxSyncPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'WebDAV password or app password'**
  String get auxSyncPasswordLabel;

  /// No description provided for @auxSyncCredentialNote.
  ///
  /// In en, this message translates to:
  /// **'Connection settings are stored only in the local encrypted vault. The server can see only the size and modification time of encrypted files.'**
  String get auxSyncCredentialNote;

  /// No description provided for @auxSyncPrepareTitle.
  ///
  /// In en, this message translates to:
  /// **'Prepare sync'**
  String get auxSyncPrepareTitle;

  /// No description provided for @auxSyncPrepareDescription.
  ///
  /// In en, this message translates to:
  /// **'Selecting “Save connection and preview” saves the settings above and connects to the server to read encrypted records.'**
  String get auxSyncPrepareDescription;

  /// No description provided for @auxSyncMasterLabel.
  ///
  /// In en, this message translates to:
  /// **'App master password'**
  String get auxSyncMasterLabel;

  /// No description provided for @auxSyncRemoteMasterLabel.
  ///
  /// In en, this message translates to:
  /// **'New remote master password (usually blank)'**
  String get auxSyncRemoteMasterLabel;

  /// No description provided for @auxSyncMasterNote.
  ///
  /// In en, this message translates to:
  /// **'After another device changes the master password, enter the new password here; after a successful sync this device switches to it too. The master password is never stored or sent to the server.'**
  String get auxSyncMasterNote;

  /// No description provided for @auxSyncPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync preview'**
  String get auxSyncPreviewTitle;

  /// No description provided for @auxSyncPreviewSummary.
  ///
  /// In en, this message translates to:
  /// **'{local} local records · {remote} remote records · {conflicts} conflicts'**
  String auxSyncPreviewSummary(int local, int remote, int conflicts);

  /// No description provided for @auxSyncPreviewNote.
  ///
  /// In en, this message translates to:
  /// **'Independent changes merge automatically. Conflicts must be resolved one by one; both sides are backed up encrypted before upload.'**
  String get auxSyncPreviewNote;

  /// No description provided for @auxSyncBranchInfo.
  ///
  /// In en, this message translates to:
  /// **'{branch}\nThe left side is the local and confirmed merge result; the right side is this remote branch. {remaining} branches remain; upload happens after all are confirmed.'**
  String auxSyncBranchInfo(String branch, int remaining);

  /// No description provided for @auxSyncReveal.
  ///
  /// In en, this message translates to:
  /// **'Show details (including passwords and private keys)'**
  String get auxSyncReveal;

  /// No description provided for @auxSyncNoConflicts.
  ///
  /// In en, this message translates to:
  /// **'No conflicts; ready to sync'**
  String get auxSyncNoConflicts;

  /// No description provided for @auxSyncLocalConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Local and confirmed branches'**
  String get auxSyncLocalConfirmed;

  /// No description provided for @auxSyncLocalVersion.
  ///
  /// In en, this message translates to:
  /// **'Local version'**
  String get auxSyncLocalVersion;

  /// No description provided for @auxSyncChooseVersion.
  ///
  /// In en, this message translates to:
  /// **'Choose the version to keep'**
  String get auxSyncChooseVersion;

  /// No description provided for @auxSyncKeepMerged.
  ///
  /// In en, this message translates to:
  /// **'Keep the current merge result'**
  String get auxSyncKeepMerged;

  /// No description provided for @auxSyncKeepLocal.
  ///
  /// In en, this message translates to:
  /// **'Keep local'**
  String get auxSyncKeepLocal;

  /// No description provided for @auxSyncTakeBranch.
  ///
  /// In en, this message translates to:
  /// **'Use this branch'**
  String get auxSyncTakeBranch;

  /// No description provided for @auxSyncKeepRemote.
  ///
  /// In en, this message translates to:
  /// **'Keep remote'**
  String get auxSyncKeepRemote;

  /// No description provided for @auxSyncBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Local encrypted backups'**
  String get auxSyncBackupTitle;

  /// No description provided for @auxSyncRestoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore sync backup'**
  String get auxSyncRestoreBackup;

  /// No description provided for @auxSyncNoBackup.
  ///
  /// In en, this message translates to:
  /// **'No records yet. Both sides are saved before sync, and restoring changes only local records.'**
  String get auxSyncNoBackup;

  /// No description provided for @auxSyncMigrate.
  ///
  /// In en, this message translates to:
  /// **'Migrate to a new sync address'**
  String get auxSyncMigrate;

  /// No description provided for @auxSyncReprepare.
  ///
  /// In en, this message translates to:
  /// **'Preview again'**
  String get auxSyncReprepare;

  /// No description provided for @auxSyncBusy.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get auxSyncBusy;

  /// No description provided for @auxSyncPrepare.
  ///
  /// In en, this message translates to:
  /// **'Save connection and preview'**
  String get auxSyncPrepare;

  /// No description provided for @auxSyncNextBranch.
  ///
  /// In en, this message translates to:
  /// **'Confirm and process the next branch'**
  String get auxSyncNextBranch;

  /// No description provided for @auxSyncCommit.
  ///
  /// In en, this message translates to:
  /// **'Sync confirmed versions'**
  String get auxSyncCommit;

  /// No description provided for @auxSyncPageClosed.
  ///
  /// In en, this message translates to:
  /// **'The sync page is closed'**
  String get auxSyncPageClosed;

  /// No description provided for @auxSyncDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard unsubmitted sync information?'**
  String get auxSyncDiscardTitle;

  /// No description provided for @auxSyncDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'Closing does not save connection settings or connect to the server.'**
  String get auxSyncDiscardBody;

  /// No description provided for @auxSyncContinueEditing.
  ///
  /// In en, this message translates to:
  /// **'Continue editing'**
  String get auxSyncContinueEditing;

  /// No description provided for @auxSyncDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard changes'**
  String get auxSyncDiscard;

  /// No description provided for @auxSyncNeedMaster.
  ///
  /// In en, this message translates to:
  /// **'Create a master password in security settings first'**
  String get auxSyncNeedMaster;

  /// No description provided for @auxSyncWrongMaster.
  ///
  /// In en, this message translates to:
  /// **'Incorrect master password'**
  String get auxSyncWrongMaster;

  /// No description provided for @auxSyncPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the sync preview. Check the connection and authorization.'**
  String get auxSyncPreviewFailed;

  /// No description provided for @auxSyncCompleted.
  ///
  /// In en, this message translates to:
  /// **'Sync complete; pre-sync versions of both sides are saved in local encrypted backups'**
  String get auxSyncCompleted;

  /// No description provided for @auxSyncCommitFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync did not complete; local data and both backups are retained. Preview again to verify the remote state.'**
  String get auxSyncCommitFailed;

  /// No description provided for @auxSyncMigrated.
  ///
  /// In en, this message translates to:
  /// **'A new sync address has been filled in. Enter the master password and preview to publish current local records to the new address; all history at the old address is retained. Other devices must switch to this new address and preview to merge their offline changes.'**
  String get auxSyncMigrated;

  /// No description provided for @auxSyncRestored.
  ///
  /// In en, this message translates to:
  /// **'Local records restored. The pre-restore version can be undone; the remote side is unchanged.'**
  String get auxSyncRestored;

  /// No description provided for @auxSyncDeletedEntry.
  ///
  /// In en, this message translates to:
  /// **'Delete this entry'**
  String get auxSyncDeletedEntry;

  /// No description provided for @auxSyncHostSummary.
  ///
  /// In en, this message translates to:
  /// **'{name}\n{endpoint}\nGroup: {group}\nJumps: {jumps}\nCredentials hidden'**
  String auxSyncHostSummary(
    String name,
    String endpoint,
    String group,
    String jumps,
  );

  /// No description provided for @auxSyncSnippetHidden.
  ///
  /// In en, this message translates to:
  /// **'Snippet content is hidden; show details to compare it'**
  String get auxSyncSnippetHidden;

  /// No description provided for @auxSyncAuthExpired.
  ///
  /// In en, this message translates to:
  /// **'Preview authorization expired. Reopen sync.'**
  String get auxSyncAuthExpired;

  /// No description provided for @auxRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Restore did not complete; current data is kept. Try again.'**
  String get auxRestoreFailed;

  /// No description provided for @auxRestoreHost.
  ///
  /// In en, this message translates to:
  /// **'Host: {name}'**
  String auxRestoreHost(String name);

  /// No description provided for @auxRestoreSnippet.
  ///
  /// In en, this message translates to:
  /// **'Snippet: {name}'**
  String auxRestoreSnippet(String name);

  /// No description provided for @auxRestoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore local backup'**
  String get auxRestoreTitle;

  /// No description provided for @auxRestoreIntro.
  ///
  /// In en, this message translates to:
  /// **'The selected version replaces local hosts, credentials, and snippets. The pre-restore version is kept so you can undo the restore here. The next sync still requires preview confirmation.'**
  String get auxRestoreIntro;

  /// No description provided for @auxRestoreBackupTime.
  ///
  /// In en, this message translates to:
  /// **'Backup time: {time}'**
  String auxRestoreBackupTime(String time);

  /// No description provided for @auxRestoreBackupSource.
  ///
  /// In en, this message translates to:
  /// **'Backup source: {source}'**
  String auxRestoreBackupSource(String source);

  /// No description provided for @auxRestoreVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Choose version'**
  String get auxRestoreVersionLabel;

  /// No description provided for @auxRestoreVersionLocal.
  ///
  /// In en, this message translates to:
  /// **'Local version before sync'**
  String get auxRestoreVersionLocal;

  /// No description provided for @auxRestoreVersionRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote version before sync'**
  String get auxRestoreVersionRemote;

  /// No description provided for @auxRestoreVersionUndo.
  ///
  /// In en, this message translates to:
  /// **'Version before restore (undo restore)'**
  String get auxRestoreVersionUndo;

  /// No description provided for @auxRestoreVersionBranch.
  ///
  /// In en, this message translates to:
  /// **'Remote branch before sync {index}'**
  String auxRestoreVersionBranch(int index);

  /// No description provided for @auxRestoreCounts.
  ///
  /// In en, this message translates to:
  /// **'Added {added} · changed {changed} · removed {removed}'**
  String auxRestoreCounts(int added, int changed, int removed);

  /// No description provided for @auxRestoreHidden.
  ///
  /// In en, this message translates to:
  /// **'Credentials and snippet content are hidden.'**
  String get auxRestoreHidden;

  /// No description provided for @auxRestoreMore.
  ///
  /// In en, this message translates to:
  /// **'{count} more changes'**
  String auxRestoreMore(int count);

  /// No description provided for @auxRestoreMasterLabel.
  ///
  /// In en, this message translates to:
  /// **'Current app master password'**
  String get auxRestoreMasterLabel;

  /// No description provided for @auxRestoreBusy.
  ///
  /// In en, this message translates to:
  /// **'Restoring…'**
  String get auxRestoreBusy;

  /// No description provided for @auxRestoreCommit.
  ///
  /// In en, this message translates to:
  /// **'Replace local records'**
  String get auxRestoreCommit;

  /// No description provided for @auxTerminalSelectFirst.
  ///
  /// In en, this message translates to:
  /// **'Select terminal output first'**
  String get auxTerminalSelectFirst;

  /// No description provided for @auxTerminalCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied the selection'**
  String get auxTerminalCopied;

  /// No description provided for @auxTerminalClipboardWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not write to the clipboard. Try again.'**
  String get auxTerminalClipboardWriteFailed;

  /// No description provided for @auxTerminalClipboardEmpty.
  ///
  /// In en, this message translates to:
  /// **'The clipboard has no text to paste'**
  String get auxTerminalClipboardEmpty;

  /// No description provided for @auxTerminalClipboardReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read the clipboard. Try again.'**
  String get auxTerminalClipboardReadFailed;

  /// No description provided for @auxTerminalCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy selection'**
  String get auxTerminalCopy;

  /// No description provided for @auxTerminalPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get auxTerminalPaste;

  /// No description provided for @auxTerminalSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all output'**
  String get auxTerminalSelectAll;

  /// No description provided for @auxTerminalSearch.
  ///
  /// In en, this message translates to:
  /// **'Find output'**
  String get auxTerminalSearch;

  /// No description provided for @auxTerminalNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get auxTerminalNoMatches;

  /// No description provided for @auxTerminalCaseSensitive.
  ///
  /// In en, this message translates to:
  /// **'Match case'**
  String get auxTerminalCaseSensitive;

  /// No description provided for @auxTerminalPreviousMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match (Shift+Enter)'**
  String get auxTerminalPreviousMatch;

  /// No description provided for @auxTerminalNextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match (Enter)'**
  String get auxTerminalNextMatch;

  /// No description provided for @auxTerminalCloseSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search (Esc)'**
  String get auxTerminalCloseSearch;

  /// No description provided for @auxTerminalSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Find in terminal output'**
  String get auxTerminalSearchHint;

  /// No description provided for @auxVncHideKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Hide keyboard'**
  String get auxVncHideKeyboard;

  /// No description provided for @auxVncShowKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Show keyboard'**
  String get auxVncShowKeyboard;

  /// No description provided for @auxVncScaleNote.
  ///
  /// In en, this message translates to:
  /// **'The screen scales with the window · clipboard and redirected files are not synchronized'**
  String get auxVncScaleNote;

  /// No description provided for @auxTrayOpen.
  ///
  /// In en, this message translates to:
  /// **'Open {app}'**
  String auxTrayOpen(String app);

  /// No description provided for @auxTrayQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get auxTrayQuit;

  /// No description provided for @duplicateLaunchTitle.
  ///
  /// In en, this message translates to:
  /// **'salp is already running'**
  String get duplicateLaunchTitle;

  /// No description provided for @duplicateLaunchDescription.
  ///
  /// In en, this message translates to:
  /// **'An existing salp instance is hidden in the tray. Choose what to do with its window.'**
  String get duplicateLaunchDescription;

  /// No description provided for @duplicateLaunchClose.
  ///
  /// In en, this message translates to:
  /// **'Close prompt'**
  String get duplicateLaunchClose;

  /// No description provided for @duplicateLaunchOpen.
  ///
  /// In en, this message translates to:
  /// **'Open existing salp'**
  String get duplicateLaunchOpen;

  /// No description provided for @duplicateLaunchRemember.
  ///
  /// In en, this message translates to:
  /// **'Remember my choice next time'**
  String get duplicateLaunchRemember;

  /// No description provided for @mcpErrorAndroidUnsupported.
  ///
  /// In en, this message translates to:
  /// **'MCP is not available on Android'**
  String get mcpErrorAndroidUnsupported;

  /// No description provided for @mcpErrorAlreadyRunning.
  ///
  /// In en, this message translates to:
  /// **'MCP is already running or changing state'**
  String get mcpErrorAlreadyRunning;

  /// No description provided for @mcpErrorInvalidListen.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid listen IP and port'**
  String get mcpErrorInvalidListen;

  /// No description provided for @mcpErrorNonLoopbackConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Listening on a non-loopback address requires confirming the plaintext risk'**
  String get mcpErrorNonLoopbackConfirmation;

  /// No description provided for @mcpErrorAllowedHosts.
  ///
  /// In en, this message translates to:
  /// **'Allowed hosts must be explicit IPs or domain names without port, wildcard, or path'**
  String get mcpErrorAllowedHosts;

  /// No description provided for @mcpErrorHostScopeMixed.
  ///
  /// In en, this message translates to:
  /// **'ALL must be the only host in an agent\'s host scope'**
  String get mcpErrorHostScopeMixed;

  /// No description provided for @mcpErrorStartCancelled.
  ///
  /// In en, this message translates to:
  /// **'MCP startup was cancelled'**
  String get mcpErrorStartCancelled;

  /// No description provided for @mcpErrorLocked.
  ///
  /// In en, this message translates to:
  /// **'Unlock salp to continue'**
  String get mcpErrorLocked;

  /// No description provided for @mcpErrorStopped.
  ///
  /// In en, this message translates to:
  /// **'MCP service has stopped'**
  String get mcpErrorStopped;

  /// No description provided for @mcpErrorAgentRevoked.
  ///
  /// In en, this message translates to:
  /// **'Agent authorization has been revoked'**
  String get mcpErrorAgentRevoked;

  /// No description provided for @mcpErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Valid MCP credentials are required'**
  String get mcpErrorUnauthorized;

  /// No description provided for @mcpErrorHostOrigin.
  ///
  /// In en, this message translates to:
  /// **'Host/Origin is not allowed'**
  String get mcpErrorHostOrigin;

  /// No description provided for @mcpErrorNoEndpoint.
  ///
  /// In en, this message translates to:
  /// **'No such endpoint'**
  String get mcpErrorNoEndpoint;

  /// No description provided for @mcpErrorTooManyRequests.
  ///
  /// In en, this message translates to:
  /// **'Too many requests'**
  String get mcpErrorTooManyRequests;

  /// No description provided for @mcpErrorRequestTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Request exceeds the 128 KiB limit'**
  String get mcpErrorRequestTooLarge;

  /// No description provided for @mcpErrorInvalidJsonRpc.
  ///
  /// In en, this message translates to:
  /// **'Invalid JSON-RPC format'**
  String get mcpErrorInvalidJsonRpc;

  /// No description provided for @mcpErrorClientContextExpired.
  ///
  /// In en, this message translates to:
  /// **'MCP client context expired; initialize again'**
  String get mcpErrorClientContextExpired;

  /// No description provided for @mcpErrorClientContextLimit.
  ///
  /// In en, this message translates to:
  /// **'Client context limit reached; restart the service'**
  String get mcpErrorClientContextLimit;

  /// No description provided for @mcpErrorUnsupportedMethod.
  ///
  /// In en, this message translates to:
  /// **'Unsupported MCP method'**
  String get mcpErrorUnsupportedMethod;

  /// No description provided for @mcpErrorOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'MCP operation failed; nothing is retried automatically'**
  String get mcpErrorOperationFailed;

  /// No description provided for @mcpErrorAuditUnavailable.
  ///
  /// In en, this message translates to:
  /// **'MCP audit storage is full or unwritable; restart MCP'**
  String get mcpErrorAuditUnavailable;

  /// No description provided for @mcpErrorScope.
  ///
  /// In en, this message translates to:
  /// **'Target is outside this agent\'s authorization'**
  String get mcpErrorScope;

  /// No description provided for @mcpErrorProtocol.
  ///
  /// In en, this message translates to:
  /// **'MCP supports dedicated SSH/Mosh sessions only'**
  String get mcpErrorProtocol;

  /// No description provided for @mcpErrorSessionChanged.
  ///
  /// In en, this message translates to:
  /// **'Session context changed; request the operation again'**
  String get mcpErrorSessionChanged;

  /// No description provided for @mcpErrorStructuredNeedsSsh.
  ///
  /// In en, this message translates to:
  /// **'Structured tools require a dedicated SSH session'**
  String get mcpErrorStructuredNeedsSsh;

  /// No description provided for @mcpErrorUnsupportedArgs.
  ///
  /// In en, this message translates to:
  /// **'Contains unsupported arguments; local file paths are not allowed'**
  String get mcpErrorUnsupportedArgs;

  /// No description provided for @mcpErrorInputSize.
  ///
  /// In en, this message translates to:
  /// **'Input must be 1-65536 bytes'**
  String get mcpErrorInputSize;

  /// No description provided for @mcpErrorToolMissing.
  ///
  /// In en, this message translates to:
  /// **'Tool does not exist'**
  String get mcpErrorToolMissing;

  /// No description provided for @mcpErrorNotApproved.
  ///
  /// In en, this message translates to:
  /// **'Operation was not approved'**
  String get mcpErrorNotApproved;

  /// No description provided for @mcpErrorSessionBusy.
  ///
  /// In en, this message translates to:
  /// **'This agent session has an operation in progress; wait for its result'**
  String get mcpErrorSessionBusy;

  /// No description provided for @mcpErrorSessionLimit.
  ///
  /// In en, this message translates to:
  /// **'Agent session limit of 16 reached'**
  String get mcpErrorSessionLimit;

  /// No description provided for @mcpErrorNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Session is not connected'**
  String get mcpErrorNotConnected;

  /// No description provided for @mcpErrorApprovalChanged.
  ///
  /// In en, this message translates to:
  /// **'Approval context changed'**
  String get mcpErrorApprovalChanged;

  /// No description provided for @mcpErrorCommandOwnership.
  ///
  /// In en, this message translates to:
  /// **'Command does not belong to this agent session'**
  String get mcpErrorCommandOwnership;

  /// No description provided for @mcpErrorStructuredConnection.
  ///
  /// In en, this message translates to:
  /// **'Structured operations require a connected dedicated SSH session'**
  String get mcpErrorStructuredConnection;

  /// No description provided for @mcpErrorCommandLimit.
  ///
  /// In en, this message translates to:
  /// **'Close old commands first; at most 16 can be retained'**
  String get mcpErrorCommandLimit;

  /// No description provided for @mcpErrorCommandInvalid.
  ///
  /// In en, this message translates to:
  /// **'Command must be 1-32768 bytes and contain no NUL'**
  String get mcpErrorCommandInvalid;

  /// No description provided for @mcpErrorCommandTimeout.
  ///
  /// In en, this message translates to:
  /// **'Command submission timed out with unknown outcome; nothing is retried automatically'**
  String get mcpErrorCommandTimeout;

  /// No description provided for @mcpErrorFileTimeout.
  ///
  /// In en, this message translates to:
  /// **'File operation timed out and may be partially complete; nothing is retried automatically'**
  String get mcpErrorFileTimeout;

  /// No description provided for @mcpErrorUploadLimit.
  ///
  /// In en, this message translates to:
  /// **'At most 4 uploads can be retained; finish or cancel one first'**
  String get mcpErrorUploadLimit;

  /// No description provided for @mcpErrorUploadManifest.
  ///
  /// In en, this message translates to:
  /// **'A 0-64 MiB length and lowercase SHA-256 are required'**
  String get mcpErrorUploadManifest;

  /// No description provided for @mcpErrorUploadOwnership.
  ///
  /// In en, this message translates to:
  /// **'Upload does not belong to this session'**
  String get mcpErrorUploadOwnership;

  /// No description provided for @mcpErrorUploadExpired.
  ///
  /// In en, this message translates to:
  /// **'Upload expired; cancel the temporary file explicitly and start again'**
  String get mcpErrorUploadExpired;

  /// No description provided for @mcpErrorUploadOffset.
  ///
  /// In en, this message translates to:
  /// **'Upload offset or length is invalid; send at most 64 KiB in order'**
  String get mcpErrorUploadOffset;

  /// No description provided for @mcpErrorUploadTempChanged.
  ///
  /// In en, this message translates to:
  /// **'Remote temporary file changed'**
  String get mcpErrorUploadTempChanged;

  /// No description provided for @mcpErrorUploadIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Upload is incomplete and will not be committed'**
  String get mcpErrorUploadIncomplete;

  /// No description provided for @mcpErrorUploadDigest.
  ///
  /// In en, this message translates to:
  /// **'SHA-256 verification failed; nothing is committed'**
  String get mcpErrorUploadDigest;

  /// No description provided for @mcpErrorUploadTempType.
  ///
  /// In en, this message translates to:
  /// **'Remote temporary file length or type changed'**
  String get mcpErrorUploadTempType;

  /// No description provided for @mcpErrorUploadTempGrew.
  ///
  /// In en, this message translates to:
  /// **'Remote temporary file grew; nothing is committed'**
  String get mcpErrorUploadTempGrew;

  /// No description provided for @mcpErrorUploadRemoteDigest.
  ///
  /// In en, this message translates to:
  /// **'Remote file SHA-256 or length mismatch; nothing is committed'**
  String get mcpErrorUploadRemoteDigest;

  /// No description provided for @mcpErrorListOffset.
  ///
  /// In en, this message translates to:
  /// **'Directory offset must be 0-10000'**
  String get mcpErrorListOffset;

  /// No description provided for @mcpErrorReadRange.
  ///
  /// In en, this message translates to:
  /// **'Read range is invalid; at most 64 KiB per call'**
  String get mcpErrorReadRange;

  /// No description provided for @mcpErrorRegularOnly.
  ///
  /// In en, this message translates to:
  /// **'Only regular files can be read'**
  String get mcpErrorRegularOnly;

  /// No description provided for @mcpErrorWriteSize.
  ///
  /// In en, this message translates to:
  /// **'A single file write is limited to 64 KiB'**
  String get mcpErrorWriteSize;

  /// No description provided for @mcpErrorOverwriteBool.
  ///
  /// In en, this message translates to:
  /// **'overwrite must be a boolean'**
  String get mcpErrorOverwriteBool;

  /// No description provided for @mcpErrorNoPosixRename.
  ///
  /// In en, this message translates to:
  /// **'Server does not advertise posix-rename@openssh.com version 1; atomic overwrite is unavailable'**
  String get mcpErrorNoPosixRename;

  /// No description provided for @mcpErrorOverwriteSource.
  ///
  /// In en, this message translates to:
  /// **'Overwrite move allows only regular files or symbolic links; directories and special files are not moved'**
  String get mcpErrorOverwriteSource;

  /// No description provided for @mcpErrorOverwriteTarget.
  ///
  /// In en, this message translates to:
  /// **'Overwrite target allows only regular files or symbolic links; directories and special files are not deleted'**
  String get mcpErrorOverwriteTarget;

  /// No description provided for @mcpErrorBatchSize.
  ///
  /// In en, this message translates to:
  /// **'Batch operations must contain 1-100 items'**
  String get mcpErrorBatchSize;

  /// No description provided for @mcpErrorBatchEntry.
  ///
  /// In en, this message translates to:
  /// **'Batch entry is invalid'**
  String get mcpErrorBatchEntry;

  /// No description provided for @mcpErrorBatchKind.
  ///
  /// In en, this message translates to:
  /// **'Only move or remove is supported'**
  String get mcpErrorBatchKind;

  /// No description provided for @mcpErrorBatchArgs.
  ///
  /// In en, this message translates to:
  /// **'Batch entry arguments are invalid'**
  String get mcpErrorBatchArgs;

  /// No description provided for @mcpErrorPathChoice.
  ///
  /// In en, this message translates to:
  /// **'Provide exactly one of {key} or {key}Base64'**
  String mcpErrorPathChoice(String key);

  /// No description provided for @mcpErrorRemotePath.
  ///
  /// In en, this message translates to:
  /// **'Remote path must be 1-4096 bytes and contain no NUL'**
  String get mcpErrorRemotePath;

  /// No description provided for @mcpErrorOutputOffset.
  ///
  /// In en, this message translates to:
  /// **'Output offset is invalid'**
  String get mcpErrorOutputOffset;

  /// No description provided for @mcpExecutionInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Transfer interrupted'**
  String get mcpExecutionInterrupted;

  /// No description provided for @mcpExecutionSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get mcpExecutionSent;

  /// No description provided for @mcpExecutionSending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get mcpExecutionSending;

  /// No description provided for @mcpExecutionInteractiveUnknown.
  ///
  /// In en, this message translates to:
  /// **'interactive output region; command completion unknown'**
  String get mcpExecutionInteractiveUnknown;

  /// No description provided for @mcpExecutionWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for execution result…'**
  String get mcpExecutionWaiting;

  /// No description provided for @mcpExecutionInterruptedUnknown.
  ///
  /// In en, this message translates to:
  /// **'Interrupted · outcome unknown'**
  String get mcpExecutionInterruptedUnknown;

  /// No description provided for @mcpExecutionExitUnknown.
  ///
  /// In en, this message translates to:
  /// **'Exit status unknown'**
  String get mcpExecutionExitUnknown;

  /// No description provided for @mcpExecutionExit.
  ///
  /// In en, this message translates to:
  /// **'exit {code}'**
  String mcpExecutionExit(int code);

  /// No description provided for @mcpExecutionHeader.
  ///
  /// In en, this message translates to:
  /// **'{agent} #{sequence} · {client}'**
  String mcpExecutionHeader(String agent, int sequence, String client);

  /// No description provided for @mcpExecutionTruncated.
  ///
  /// In en, this message translates to:
  /// **'Output truncated (256 KiB)'**
  String get mcpExecutionTruncated;

  /// No description provided for @mcpApprovalTitle.
  ///
  /// In en, this message translates to:
  /// **'{agent} requests an operation'**
  String mcpApprovalTitle(String agent);

  /// No description provided for @mcpApprovalSession.
  ///
  /// In en, this message translates to:
  /// **'Dedicated session {sessionId}'**
  String mcpApprovalSession(String sessionId);

  /// No description provided for @mcpApprovalBytes.
  ///
  /// In en, this message translates to:
  /// **'Bytes: {count}. Invisible bytes and backslashes are shown as \\xHH. Approval applies only to this exact input.'**
  String mcpApprovalBytes(int count);

  /// No description provided for @mcpApprovalWarning.
  ///
  /// In en, this message translates to:
  /// **'Remote commands may modify data or use remote networks and credentials. This approval expires after lock, manual input, or session changes.'**
  String get mcpApprovalWarning;

  /// No description provided for @mcpDeny.
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get mcpDeny;

  /// No description provided for @mcpApproveOnce.
  ///
  /// In en, this message translates to:
  /// **'Approve once'**
  String get mcpApproveOnce;

  /// No description provided for @mcpNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an agent name and select a host scope'**
  String get mcpNameRequired;

  /// No description provided for @mcpYoloTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow these hosts without per-operation approval?'**
  String get mcpYoloTitle;

  /// No description provided for @mcpYoloBody.
  ///
  /// In en, this message translates to:
  /// **'YOLO applies globally to every agent. Agents can send arbitrary remote commands that may delete data or access remote networks; host keys and app lock still apply.'**
  String get mcpYoloBody;

  /// No description provided for @mcpCreated.
  ///
  /// In en, this message translates to:
  /// **'Created; it can access only the selected hosts'**
  String get mcpCreated;

  /// No description provided for @mcpCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Creation failed or the authorization expired'**
  String get mcpCreateFailed;

  /// No description provided for @mcpInvalidPort.
  ///
  /// In en, this message translates to:
  /// **'Invalid port'**
  String get mcpInvalidPort;

  /// No description provided for @mcpInvalidListenIp.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid listen IP'**
  String get mcpInvalidListenIp;

  /// No description provided for @mcpNonLoopbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow plaintext listening on a non-loopback address?'**
  String get mcpNonLoopbackTitle;

  /// No description provided for @mcpNonLoopbackBody.
  ///
  /// In en, this message translates to:
  /// **'Listening on {ip}:{port} lets other devices connect. HTTP sends agent keys, commands, and output in plaintext, so a passive listener may gain remote operation authority. Do not expose this directly to the internet. Allowed host headers: {hosts}.'**
  String mcpNonLoopbackBody(String ip, int port, String hosts);

  /// No description provided for @mcpServiceOpFailed.
  ///
  /// In en, this message translates to:
  /// **'Service operation failed; check the address, port, and authorization state'**
  String get mcpServiceOpFailed;

  /// No description provided for @mcpTitle.
  ///
  /// In en, this message translates to:
  /// **'MCP service and clients'**
  String get mcpTitle;

  /// No description provided for @mcpIntro.
  ///
  /// In en, this message translates to:
  /// **'Listens on 127.0.0.1:7789 by default and requires a header key. Non-loopback listening needs separate confirmation. Agents use dedicated terminals and independent SSH/SFTP channels and cannot operate a local shell, serial port, or arbitrary local files. One global approval level applies to every agent. The service is off by default. The audit log records metadata only, is encrypted locally for 7 days, and totals about 20 MiB.'**
  String get mcpIntro;

  /// No description provided for @mcpListenIpLabel.
  ///
  /// In en, this message translates to:
  /// **'Listen IP'**
  String get mcpListenIpLabel;

  /// No description provided for @mcpPortLabel.
  ///
  /// In en, this message translates to:
  /// **'Port (0 lets the system assign one)'**
  String get mcpPortLabel;

  /// No description provided for @mcpAllowedHostsLabel.
  ///
  /// In en, this message translates to:
  /// **'Actual access host names or IPs'**
  String get mcpAllowedHostsLabel;

  /// No description provided for @mcpAllowedHostsHelper.
  ///
  /// In en, this message translates to:
  /// **'Comma-separated, no port. Loopback listeners derive localhost automatically; when listening on 0.0.0.0 or ::, enter the actual access addresses. Host and Origin checks are derived from the listen address.'**
  String get mcpAllowedHostsHelper;

  /// No description provided for @mcpStop.
  ///
  /// In en, this message translates to:
  /// **'Stop MCP and close agent sessions'**
  String get mcpStop;

  /// No description provided for @mcpStart.
  ///
  /// In en, this message translates to:
  /// **'Start MCP'**
  String get mcpStart;

  /// No description provided for @mcpViewAudit.
  ///
  /// In en, this message translates to:
  /// **'View local audit'**
  String get mcpViewAudit;

  /// No description provided for @mcpAgentSummary.
  ///
  /// In en, this message translates to:
  /// **'{mode} · {count, plural, =0{no hosts} one{1 host} other{{count} hosts}}'**
  String mcpAgentSummary(String mode, int count);

  /// No description provided for @mcpRevokeAgent.
  ///
  /// In en, this message translates to:
  /// **'Revoke agent'**
  String get mcpRevokeAgent;

  /// No description provided for @mcpRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Revocation did not complete; try again'**
  String get mcpRevokeFailed;

  /// No description provided for @mcpNewAgentLabel.
  ///
  /// In en, this message translates to:
  /// **'New agent name'**
  String get mcpNewAgentLabel;

  /// No description provided for @mcpKeepOnSystemLock.
  ///
  /// In en, this message translates to:
  /// **'Keep MCP available while the screen is locked'**
  String get mcpKeepOnSystemLock;

  /// No description provided for @mcpKeepOnSystemLockHelper.
  ///
  /// In en, this message translates to:
  /// **'Authorized MCP clients can still run remote commands within their permissions. The local window and interactive input stay locked. Manual locks and master password prompts still pause MCP.'**
  String get mcpKeepOnSystemLockHelper;

  /// No description provided for @mcpGlobalModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Global permission level'**
  String get mcpGlobalModeLabel;

  /// No description provided for @mcpGlobalModeHelper.
  ///
  /// In en, this message translates to:
  /// **'Applies to every agent on its next operation. Approve asks for every action, Smart skips structured reads only, and YOLO skips per-operation approval.'**
  String get mcpGlobalModeHelper;

  /// No description provided for @mcpModeApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve every operation'**
  String get mcpModeApprove;

  /// No description provided for @mcpModeSmart.
  ///
  /// In en, this message translates to:
  /// **'Smart: reads need no approval, input still does'**
  String get mcpModeSmart;

  /// No description provided for @mcpModeYolo.
  ///
  /// In en, this message translates to:
  /// **'YOLO: no per-operation approval'**
  String get mcpModeYolo;

  /// No description provided for @mcpModeChangeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not change the global permission level; try again'**
  String get mcpModeChangeFailed;

  /// No description provided for @mcpHostScopeLabel.
  ///
  /// In en, this message translates to:
  /// **'Allowed hosts (editable after creation; unlock management first)'**
  String get mcpHostScopeLabel;

  /// No description provided for @mcpAllHostsOption.
  ///
  /// In en, this message translates to:
  /// **'All hosts (including future ones)'**
  String get mcpAllHostsOption;

  /// No description provided for @mcpAllHostsWarning.
  ///
  /// In en, this message translates to:
  /// **'Risk: this agent can operate every current and future host in the vault. Do not use it unless the agent is fully trusted.'**
  String get mcpAllHostsWarning;

  /// No description provided for @mcpAgentAllHosts.
  ///
  /// In en, this message translates to:
  /// **'All hosts'**
  String get mcpAgentAllHosts;

  /// No description provided for @mcpAgentHostCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No hosts} one{1 host} other{{count} hosts}}'**
  String mcpAgentHostCount(int count);

  /// No description provided for @mcpDeletedHostCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 deleted host} other{{count} deleted hosts}}'**
  String mcpDeletedHostCount(int count);

  /// No description provided for @mcpDeletedHost.
  ///
  /// In en, this message translates to:
  /// **'Deleted host'**
  String get mcpDeletedHost;

  /// No description provided for @mcpEditScope.
  ///
  /// In en, this message translates to:
  /// **'Edit host scope'**
  String get mcpEditScope;

  /// No description provided for @mcpSaveScope.
  ///
  /// In en, this message translates to:
  /// **'Save host scope'**
  String get mcpSaveScope;

  /// No description provided for @mcpCleanDeletedHosts.
  ///
  /// In en, this message translates to:
  /// **'Remove deleted host entries'**
  String get mcpCleanDeletedHosts;

  /// No description provided for @mcpScopeUpdated.
  ///
  /// In en, this message translates to:
  /// **'Host scope updated'**
  String get mcpScopeUpdated;

  /// No description provided for @mcpScopeEditFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the host scope; unlock management and try again'**
  String get mcpScopeEditFailed;

  /// No description provided for @mcpCreatedAllHosts.
  ///
  /// In en, this message translates to:
  /// **'Created; it can access all current and future hosts'**
  String get mcpCreatedAllHosts;

  /// No description provided for @mcpCreateAgent.
  ///
  /// In en, this message translates to:
  /// **'Create agent and random key'**
  String get mcpCreateAgent;

  /// No description provided for @mcpTokenWarning.
  ///
  /// In en, this message translates to:
  /// **'Save this key and use it in the Authorization header. It is shown only for this creation.'**
  String get mcpTokenWarning;

  /// No description provided for @mcpCopyKey.
  ///
  /// In en, this message translates to:
  /// **'Copy key'**
  String get mcpCopyKey;

  /// No description provided for @mcpClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get mcpClose;

  /// No description provided for @storageHostAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid host address and port'**
  String get storageHostAddressInvalid;

  /// No description provided for @storageHostUsernameRequired.
  ///
  /// In en, this message translates to:
  /// **'Username cannot be empty'**
  String get storageHostUsernameRequired;

  /// No description provided for @storageHostJumpPathInvalid.
  ///
  /// In en, this message translates to:
  /// **'The jump path is invalid or forms a loop'**
  String get storageHostJumpPathInvalid;

  /// No description provided for @storageFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The file exceeds the size limit'**
  String get storageFileTooLarge;

  /// No description provided for @storageHostKeyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid host key'**
  String get storageHostKeyInvalid;

  /// No description provided for @storageDocumentCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to create the target file'**
  String get storageDocumentCreateFailed;

  /// No description provided for @storageDocumentsPickerBusy.
  ///
  /// In en, this message translates to:
  /// **'A file picker is already open'**
  String get storageDocumentsPickerBusy;

  /// No description provided for @storageDocumentsPickerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unable to open the directory picker'**
  String get storageDocumentsPickerUnavailable;

  /// No description provided for @storageDocumentsConflict.
  ///
  /// In en, this message translates to:
  /// **'The target already exists'**
  String get storageDocumentsConflict;

  /// No description provided for @storageDocumentsIoFailed.
  ///
  /// In en, this message translates to:
  /// **'File operation failed; check access or available space'**
  String get storageDocumentsIoFailed;

  /// No description provided for @storageDocumentsPermission.
  ///
  /// In en, this message translates to:
  /// **'Unable to retain directory access'**
  String get storageDocumentsPermission;

  /// No description provided for @storageDocumentsClosed.
  ///
  /// In en, this message translates to:
  /// **'The window was closed'**
  String get storageDocumentsClosed;

  /// No description provided for @storageDocumentsFailed.
  ///
  /// In en, this message translates to:
  /// **'File operation failed'**
  String get storageDocumentsFailed;

  /// No description provided for @storageDownloadCommitDenied.
  ///
  /// In en, this message translates to:
  /// **'Unable to commit the download: the target already exists or the filesystem refused the operation'**
  String get storageDownloadCommitDenied;

  /// No description provided for @storageDownloadCommitUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unable to commit the download: the target already exists or the filesystem does not support hard links'**
  String get storageDownloadCommitUnsupported;

  /// No description provided for @storageBackgroundRequestCancelled.
  ///
  /// In en, this message translates to:
  /// **'Background request was cancelled'**
  String get storageBackgroundRequestCancelled;

  /// No description provided for @storageBackgroundUrlScheme.
  ///
  /// In en, this message translates to:
  /// **'Enter an HTTP or HTTPS image address'**
  String get storageBackgroundUrlScheme;

  /// No description provided for @storageBackgroundTooManyRedirects.
  ///
  /// In en, this message translates to:
  /// **'Too many image address redirects'**
  String get storageBackgroundTooManyRedirects;

  /// No description provided for @storageBackgroundRedirectInvalid.
  ///
  /// In en, this message translates to:
  /// **'The redirect address is invalid'**
  String get storageBackgroundRedirectInvalid;

  /// No description provided for @storageBackgroundHttpFailure.
  ///
  /// In en, this message translates to:
  /// **'The image server did not return a successful response'**
  String get storageBackgroundHttpFailure;

  /// No description provided for @storageBackgroundTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The image exceeds 10 MiB'**
  String get storageBackgroundTooLarge;

  /// No description provided for @storageBackgroundFetchFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to fetch the image'**
  String get storageBackgroundFetchFailed;

  /// No description provided for @storageBackgroundUnsupportedImage.
  ///
  /// In en, this message translates to:
  /// **'Only PNG, JPEG, and static WebP images are supported'**
  String get storageBackgroundUnsupportedImage;

  /// No description provided for @storageBackgroundTooManyPixels.
  ///
  /// In en, this message translates to:
  /// **'The image exceeds 25 MP'**
  String get storageBackgroundTooManyPixels;

  /// No description provided for @storageBackgroundAnimated.
  ///
  /// In en, this message translates to:
  /// **'Choose a static image'**
  String get storageBackgroundAnimated;

  /// No description provided for @storageHighlightRuleLength.
  ///
  /// In en, this message translates to:
  /// **'A rule must be 1–256 characters'**
  String get storageHighlightRuleLength;

  /// No description provided for @storageHighlightRuleInvalidRegex.
  ///
  /// In en, this message translates to:
  /// **'Invalid regular expression'**
  String get storageHighlightRuleInvalidRegex;

  /// No description provided for @storageHighlightTooManyRules.
  ///
  /// In en, this message translates to:
  /// **'At most 64 rules'**
  String get storageHighlightTooManyRules;

  /// No description provided for @storageHighlightParseFailed.
  ///
  /// In en, this message translates to:
  /// **'Rule parsing failed'**
  String get storageHighlightParseFailed;

  /// No description provided for @storageHighlightWorkerFailed.
  ///
  /// In en, this message translates to:
  /// **'Rule evaluation timed out or failed; rule coloring is disabled for this session while the terminal keeps running'**
  String get storageHighlightWorkerFailed;

  /// No description provided for @storageMasterPasswordTooShort.
  ///
  /// In en, this message translates to:
  /// **'The master password must be at least 8 characters'**
  String get storageMasterPasswordTooShort;

  /// No description provided for @storageSessionLogTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Log file is too large'**
  String get storageSessionLogTooLarge;

  /// No description provided for @storageSessionLogTruncated.
  ///
  /// In en, this message translates to:
  /// **'The end of the log file is incomplete'**
  String get storageSessionLogTruncated;

  /// No description provided for @storageSessionLogRecordTruncated.
  ///
  /// In en, this message translates to:
  /// **'A log record is incomplete'**
  String get storageSessionLogRecordTruncated;

  /// No description provided for @storageFontCollectionInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid font collection'**
  String get storageFontCollectionInvalid;

  /// No description provided for @storageFontCollectionIndexInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid font collection index'**
  String get storageFontCollectionIndexInvalid;

  /// No description provided for @storageFontFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The font file is too large'**
  String get storageFontFileTooLarge;

  /// No description provided for @storageFontListFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to read the system font list'**
  String get storageFontListFailed;

  /// No description provided for @storageLogPolicyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid log rules: at most 32 rules, each 1–256 characters'**
  String get storageLogPolicyInvalid;

  /// No description provided for @storageLogRuleRegexInvalid.
  ///
  /// In en, this message translates to:
  /// **'Rule {index} is not a valid regular expression'**
  String storageLogRuleRegexInvalid(int index);

  /// No description provided for @storageLogRuleEmptyMatch.
  ///
  /// In en, this message translates to:
  /// **'Rule {index} matches an empty string'**
  String storageLogRuleEmptyMatch(int index);

  /// No description provided for @storageLogPolicyDescriptionRedacted.
  ///
  /// In en, this message translates to:
  /// **'Redacts with {ruleCount} regex rules (each match becomes a random <…>, and matches do not span lines); stored encrypted only on this device and never synced; at most {totalMiB} MiB of logs per host, kept for {retentionDays} days. At the per-host limit, the oldest stopped logs for that host are removed; an active log rolls over to a new file and keeps recording.'**
  String storageLogPolicyDescriptionRedacted(
    int ruleCount,
    int totalMiB,
    int retentionDays,
  );

  /// No description provided for @storageLogPolicyDescriptionPlain.
  ///
  /// In en, this message translates to:
  /// **'No redaction; raw output is recorded; stored encrypted only on this device and never synced; at most {totalMiB} MiB of logs per host, kept for {retentionDays} days. At the per-host limit, the oldest stopped logs for that host are removed; an active log rolls over to a new file and keeps recording.'**
  String storageLogPolicyDescriptionPlain(int totalMiB, int retentionDays);

  /// No description provided for @storageImportEntryContext.
  ///
  /// In en, this message translates to:
  /// **'Item {index}'**
  String storageImportEntryContext(int index);

  /// No description provided for @storageImportEntryInvalid.
  ///
  /// In en, this message translates to:
  /// **'{context} format is invalid'**
  String storageImportEntryInvalid(String context);

  /// No description provided for @storageImportProtocolConflict.
  ///
  /// In en, this message translates to:
  /// **'{context}: protocol markers conflict; the item was skipped'**
  String storageImportProtocolConflict(String context);

  /// No description provided for @storageImportProtocolUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{context}: unsupported or invalid protocol; the item was skipped — configure it manually'**
  String storageImportProtocolUnsupported(String context);

  /// No description provided for @storageImportProtocolUnsupportedNamed.
  ///
  /// In en, this message translates to:
  /// **'{context}: protocol {protocol} is unsupported or invalid; the item was skipped — configure it manually'**
  String storageImportProtocolUnsupportedNamed(String context, String protocol);

  /// No description provided for @storageImportRouteUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{context}: unsupported routing or network configuration; the item was skipped — configure it manually'**
  String storageImportRouteUnsupported(String context);

  /// No description provided for @storageImportLoginRouteUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{context}: login data contains unsupported routing; the item was skipped'**
  String storageImportLoginRouteUnsupported(String context);

  /// No description provided for @storageImportLoginUsernameOnly.
  ///
  /// In en, this message translates to:
  /// **'{context}: only the plaintext login username was read; credentials were not imported — configure them manually'**
  String storageImportLoginUsernameOnly(String context);

  /// No description provided for @storageImportLoginEncrypted.
  ///
  /// In en, this message translates to:
  /// **'{context}: encrypted or unreadable login credentials were not imported; unlock them in the source app and configure authentication manually'**
  String storageImportLoginEncrypted(String context);

  /// No description provided for @storageImportCredentialRefSkipped.
  ///
  /// In en, this message translates to:
  /// **'{context}: source credential references were not imported — configure them manually; no other local files are read'**
  String storageImportCredentialRefSkipped(String context);

  /// No description provided for @storageImportAuthSkipped.
  ///
  /// In en, this message translates to:
  /// **'{context}: source credentials and authentication references were not imported — configure them manually'**
  String storageImportAuthSkipped(String context);

  /// No description provided for @storageImportGroupPathInvalid.
  ///
  /// In en, this message translates to:
  /// **'{context}: the group path is invalid; the item was skipped'**
  String storageImportGroupPathInvalid(String context);

  /// No description provided for @storageImportUnknownFields.
  ///
  /// In en, this message translates to:
  /// **'{context}: fields not imported: {fields}; credentials and commands must be configured manually'**
  String storageImportUnknownFields(String context, String fields);

  /// No description provided for @storageImportEntryAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'{context}: the address, username, or port is invalid'**
  String storageImportEntryAddressInvalid(String context);

  /// No description provided for @storageImportEntryNoUser.
  ///
  /// In en, this message translates to:
  /// **'{context}: no readable username was specified; root is used for now — confirm in the preview'**
  String storageImportEntryNoUser(String context);

  /// No description provided for @storageImportUnsupportedFormat.
  ///
  /// In en, this message translates to:
  /// **'Unsupported import format'**
  String get storageImportUnsupportedFormat;

  /// No description provided for @storageImportNyaVersion.
  ///
  /// In en, this message translates to:
  /// **'Only readable NyaTerm JSON version 1 is supported here; encrypted .nya backups use the backup password import path'**
  String get storageImportNyaVersion;

  /// No description provided for @storageImportUnrecognizedStructure.
  ///
  /// In en, this message translates to:
  /// **'Unrecognized configuration structure; a sessions/hosts array is required'**
  String get storageImportUnrecognizedStructure;

  /// No description provided for @storageImportCredentialsNotImported.
  ///
  /// In en, this message translates to:
  /// **'The source credential store and references were not imported; configure passwords, private keys, and passphrases manually. Referenced local files are not read.'**
  String get storageImportCredentialsNotImported;

  /// No description provided for @storageImportRootGroupsSkipped.
  ///
  /// In en, this message translates to:
  /// **'Root-level standalone groups were not imported (including empty groups); only group paths declared on sessions are kept.'**
  String get storageImportRootGroupsSkipped;

  /// No description provided for @storageImportRootFieldsSkipped.
  ///
  /// In en, this message translates to:
  /// **'Root-level fields not imported: {fields}; field contents and referenced files are not read.'**
  String storageImportRootFieldsSkipped(String fields);

  /// No description provided for @storageImportUnterminatedQuote.
  ///
  /// In en, this message translates to:
  /// **'Unterminated quote or escape in the configuration'**
  String get storageImportUnterminatedQuote;

  /// No description provided for @storageImportIncludeOutsideRoot.
  ///
  /// In en, this message translates to:
  /// **'Include is outside the selected directory'**
  String get storageImportIncludeOutsideRoot;

  /// No description provided for @storageImportIncludeLimits.
  ///
  /// In en, this message translates to:
  /// **'Include exceeded the cycle, depth, or file-count limit'**
  String get storageImportIncludeLimits;

  /// No description provided for @storageImportConditionalInclude.
  ///
  /// In en, this message translates to:
  /// **'Include inside Host/Match blocks is not expanded yet; move it to the top of the file and retry'**
  String get storageImportConditionalInclude;

  /// No description provided for @storageImportIncludeMissingPath.
  ///
  /// In en, this message translates to:
  /// **'Include is missing a path'**
  String get storageImportIncludeMissingPath;

  /// No description provided for @storageImportIncludeVariables.
  ///
  /// In en, this message translates to:
  /// **'Include does not support variables or character-set matching yet'**
  String get storageImportIncludeVariables;

  /// No description provided for @storageImportIncludeHome.
  ///
  /// In en, this message translates to:
  /// **'Include home directory is outside the selected scope'**
  String get storageImportIncludeHome;

  /// No description provided for @storageImportIncludeTooManyEntries.
  ///
  /// In en, this message translates to:
  /// **'Include directory has too many entries'**
  String get storageImportIncludeTooManyEntries;

  /// No description provided for @storageImportIncludeSymlink.
  ///
  /// In en, this message translates to:
  /// **'Include symbolic link escapes the selected directory'**
  String get storageImportIncludeSymlink;

  /// No description provided for @storageImportIncludeTooManyMatches.
  ///
  /// In en, this message translates to:
  /// **'Include matched too many files'**
  String get storageImportIncludeTooManyMatches;

  /// No description provided for @storageImportIncludeNoMatch.
  ///
  /// In en, this message translates to:
  /// **'Include {pattern} matched no files'**
  String storageImportIncludeNoMatch(String pattern);

  /// No description provided for @storageImportIncludeNotFile.
  ///
  /// In en, this message translates to:
  /// **'Include target is not a regular file'**
  String get storageImportIncludeNotFile;

  /// No description provided for @storageImportIncludeExpanded.
  ///
  /// In en, this message translates to:
  /// **'Include was expanded inside the selected directory; relative paths and ~/ are rooted there. Line numbers refer to the expanded file. No configuration commands were executed.'**
  String get storageImportIncludeExpanded;

  /// No description provided for @storageImportSyntaxInvalid.
  ///
  /// In en, this message translates to:
  /// **'Line {line} has invalid syntax and was not imported'**
  String storageImportSyntaxInvalid(int line);

  /// No description provided for @storageImportMatchSkipped.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: the Match condition was not imported; following conditional settings are skipped'**
  String storageImportMatchSkipped(int line);

  /// No description provided for @storageImportDirectiveUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: {keyword} was not imported'**
  String storageImportDirectiveUnsupported(int line, String keyword);

  /// No description provided for @storageImportDirectiveIdentityFile.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: {keyword} was not imported; choose the private key manually in the host editor'**
  String storageImportDirectiveIdentityFile(int line, String keyword);

  /// No description provided for @storageImportUnresolvedRoute.
  ///
  /// In en, this message translates to:
  /// **'{alias}: contains unresolved routing or Include; the item was skipped — configure it manually'**
  String storageImportUnresolvedRoute(String alias);

  /// No description provided for @storageImportInvalidHost.
  ///
  /// In en, this message translates to:
  /// **'{alias}: host or port is invalid; not imported'**
  String storageImportInvalidHost(String alias);

  /// No description provided for @storageImportNoUser.
  ///
  /// In en, this message translates to:
  /// **'{alias}: no User specified; root is used for now — confirm in the preview'**
  String storageImportNoUser(String alias);

  /// No description provided for @storageImportVariablesUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{alias}: configuration variable expansion is not implemented; not imported'**
  String storageImportVariablesUnsupported(String alias);

  /// No description provided for @storageImportJumpCycle.
  ///
  /// In en, this message translates to:
  /// **'{alias}: jump hosts form a cycle'**
  String storageImportJumpCycle(String alias);

  /// No description provided for @storageImportJumpUndefined.
  ///
  /// In en, this message translates to:
  /// **'{alias}: jump host {jump} is undefined; configure it manually and import again'**
  String storageImportJumpUndefined(String alias, String jump);

  /// No description provided for @storageImportJumpInvalid.
  ///
  /// In en, this message translates to:
  /// **'{alias}: jump path is duplicated or too long'**
  String storageImportJumpInvalid(String alias);

  /// No description provided for @storageSyncRemoteChanged.
  ///
  /// In en, this message translates to:
  /// **'The remote side was changed by another device; pull again and resolve conflicts'**
  String get storageSyncRemoteChanged;

  /// No description provided for @storageSyncQuotaExceeded.
  ///
  /// In en, this message translates to:
  /// **'Sync history has reached the capacity limit; all complete versions are kept. Migrate to a new file address on the same server to continue syncing'**
  String get storageSyncQuotaExceeded;

  /// No description provided for @storageSyncConflictChoiceRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a version to keep for every conflict'**
  String get storageSyncConflictChoiceRequired;

  /// No description provided for @storageSyncVaultTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The sync vault is too large (limit 16 MiB)'**
  String get storageSyncVaultTooLarge;

  /// No description provided for @storageSyncVaultVersionUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported sync vault version'**
  String get storageSyncVaultVersionUnsupported;

  /// No description provided for @storageSyncSaltInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid salt length'**
  String get storageSyncSaltInvalid;

  /// No description provided for @storageSyncOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'The master password is incorrect or the remote vault is damaged; local data was not modified'**
  String get storageSyncOpenFailed;

  /// No description provided for @storageSyncUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use an HTTPS file address without account information (HTTP is allowed for local testing)'**
  String get storageSyncUrlInvalid;

  /// No description provided for @storageSyncEtagMissing.
  ///
  /// In en, this message translates to:
  /// **'The server did not provide a strong ETag; sync stopped to prevent overwrites'**
  String get storageSyncEtagMissing;

  /// No description provided for @storageSyncConditionalUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The server does not honor conditional writes; sync stopped and the vault will not be overwritten'**
  String get storageSyncConditionalUnsupported;

  /// No description provided for @storageSyncProbeCleanupFailed.
  ///
  /// In en, this message translates to:
  /// **'The sync check file could not be cleaned up; sync stopped — check WebDAV write and delete permissions'**
  String get storageSyncProbeCleanupFailed;

  /// No description provided for @storageSyncFetchHttpFailure.
  ///
  /// In en, this message translates to:
  /// **'Pull failed (HTTP {status}); local data was not modified'**
  String storageSyncFetchHttpFailure(int status);

  /// No description provided for @storageSyncRemoteTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The remote vault exceeds the 16 MiB limit'**
  String get storageSyncRemoteTooLarge;

  /// No description provided for @storageSyncPropfindUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The server does not support PROPFIND, which safe sync requires (HTTP {status}); local and remote versions are kept'**
  String storageSyncPropfindUnsupported(int status);

  /// No description provided for @storageSyncDirectoryCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The WebDAV directory response is damaged'**
  String get storageSyncDirectoryCorrupt;

  /// No description provided for @storageSyncUnsafeVersionUrl.
  ///
  /// In en, this message translates to:
  /// **'WebDAV returned an unsafe version address'**
  String get storageSyncUnsafeVersionUrl;

  /// No description provided for @storageSyncUnsafeVersionPath.
  ///
  /// In en, this message translates to:
  /// **'WebDAV returned an unsafe version path'**
  String get storageSyncUnsafeVersionPath;

  /// No description provided for @storageSyncUnknownObject.
  ///
  /// In en, this message translates to:
  /// **'The sync directory contains an unknown object; stopped to preserve data'**
  String get storageSyncUnknownObject;

  /// No description provided for @storageSyncCommittedMissing.
  ///
  /// In en, this message translates to:
  /// **'A committed sync version is missing; stopped to prevent reverting to old data'**
  String get storageSyncCommittedMissing;

  /// No description provided for @storageSyncCommittedCorrupt.
  ///
  /// In en, this message translates to:
  /// **'A committed sync version is damaged; stopped to prevent reverting to old data'**
  String get storageSyncCommittedCorrupt;

  /// No description provided for @storageSyncChainCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The sync version chain is damaged; all versions are kept'**
  String get storageSyncChainCorrupt;

  /// No description provided for @storageSyncLockUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The server does not support an exclusive WebDAV LOCK (HTTP {status}); safe sync stopped'**
  String storageSyncLockUnsupported(int status);

  /// No description provided for @storageSyncUploadUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'The upload was not confirmed (HTTP {status}); the old complete version is kept — pull again to verify'**
  String storageSyncUploadUnconfirmed(int status);

  /// No description provided for @storageSyncEtagInvalid.
  ///
  /// In en, this message translates to:
  /// **'A valid strong ETag is missing; overwriting was refused'**
  String get storageSyncEtagInvalid;

  /// No description provided for @storageSyncMkcolUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The server does not support the version directory MKCOL (HTTP {status}); remote data is kept'**
  String storageSyncMkcolUnsupported(int status);

  /// No description provided for @storageSyncUploadVerificationFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload integrity verification failed; the old version is kept'**
  String get storageSyncUploadVerificationFailed;

  /// No description provided for @storageSyncVersionCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The sync version content is damaged; local and remote versions are kept'**
  String get storageSyncVersionCorrupt;

  /// No description provided for @storageSyncRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get storageSyncRemote;

  /// No description provided for @storageSyncRemoteBranch.
  ///
  /// In en, this message translates to:
  /// **'Remote branch {index}/{total} ({id})'**
  String storageSyncRemoteBranch(int index, int total, String id);

  /// No description provided for @storageSyncNoPendingBranch.
  ///
  /// In en, this message translates to:
  /// **'There are no pending branches'**
  String get storageSyncNoPendingBranch;

  /// No description provided for @storageSyncInProgress.
  ///
  /// In en, this message translates to:
  /// **'Sync is already in progress'**
  String get storageSyncInProgress;

  /// No description provided for @storageSyncLocalPasswordIncorrect.
  ///
  /// In en, this message translates to:
  /// **'The local master password is incorrect'**
  String get storageSyncLocalPasswordIncorrect;

  /// No description provided for @storageSyncKeyPinMissing.
  ///
  /// In en, this message translates to:
  /// **'Local sync history is missing the data-key fingerprint; sync stopped to prevent replacement. Local and remote data are kept. Use “Migrate to a new sync address” to reinitialize'**
  String get storageSyncKeyPinMissing;

  /// No description provided for @storageSyncRemoteMissing.
  ///
  /// In en, this message translates to:
  /// **'The remote vault is missing; sync stopped and local data is kept. Check the address and the server backup'**
  String get storageSyncRemoteMissing;

  /// No description provided for @storageSyncKeyPinMismatch.
  ///
  /// In en, this message translates to:
  /// **'The remote data key does not match local sync history; sync stopped. Local and remote data are kept. Check whether the server was replaced'**
  String get storageSyncKeyPinMismatch;

  /// No description provided for @storageSyncBranchKeyMismatch.
  ///
  /// In en, this message translates to:
  /// **'A remote branch data key does not match this device; sync stopped. All branches and local data are kept'**
  String get storageSyncBranchKeyMismatch;

  /// No description provided for @storageSyncPreviewStale.
  ///
  /// In en, this message translates to:
  /// **'This sync preview is no longer valid'**
  String get storageSyncPreviewStale;

  /// No description provided for @storageSyncStateChanged.
  ///
  /// In en, this message translates to:
  /// **'The master password or sync history changed; generate a new preview'**
  String get storageSyncStateChanged;

  /// No description provided for @storageSyncLocalChanged.
  ///
  /// In en, this message translates to:
  /// **'Local configuration changed; generate a new sync preview'**
  String get storageSyncLocalChanged;

  /// No description provided for @storageSyncPendingBranches.
  ///
  /// In en, this message translates to:
  /// **'Resolve all remote branches first'**
  String get storageSyncPendingBranches;

  /// No description provided for @storageSyncCurrentPasswordIncorrect.
  ///
  /// In en, this message translates to:
  /// **'The current master password is incorrect'**
  String get storageSyncCurrentPasswordIncorrect;

  /// No description provided for @storageSyncRemoteMissingPassword.
  ///
  /// In en, this message translates to:
  /// **'The remote vault is missing; the master password was not changed'**
  String get storageSyncRemoteMissingPassword;

  /// No description provided for @storageSyncKeyPinUnbound.
  ///
  /// In en, this message translates to:
  /// **'The sync address is not yet bound to a data-key fingerprint by a sync preview; complete a sync preview before changing the master password'**
  String get storageSyncKeyPinUnbound;

  /// No description provided for @storageSyncBranchesPending.
  ///
  /// In en, this message translates to:
  /// **'The remote has multiple preserved branches; resolve sync conflicts before changing the master password'**
  String get storageSyncBranchesPending;

  /// No description provided for @storageSyncKeyPinMismatchPassword.
  ///
  /// In en, this message translates to:
  /// **'The remote data key does not match local sync history; the master password was not changed. Local and remote data are kept'**
  String get storageSyncKeyPinMismatchPassword;

  /// No description provided for @storageSyncKeyChanged.
  ///
  /// In en, this message translates to:
  /// **'The data key changed during rotation; nothing was uploaded and the master password was not changed'**
  String get storageSyncKeyChanged;

  /// No description provided for @storageSyncPasswordChanged.
  ///
  /// In en, this message translates to:
  /// **'The master password changed; verify again'**
  String get storageSyncPasswordChanged;

  /// No description provided for @storageSyncLocalSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Saving the local master password did not complete; if the remote was updated, recover by syncing with the old local password and the new remote password'**
  String get storageSyncLocalSaveFailed;

  /// No description provided for @repoAuthorityExpired.
  ///
  /// In en, this message translates to:
  /// **'The authorization context has expired'**
  String get repoAuthorityExpired;

  /// No description provided for @repoSyncBusy.
  ///
  /// In en, this message translates to:
  /// **'A sync, restore, or master password change is in progress'**
  String get repoSyncBusy;

  /// No description provided for @repoVaultKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'The decryption key is missing from system secure storage; the existing vault has been preserved'**
  String get repoVaultKeyMissing;

  /// No description provided for @repoWrongMasterPassword.
  ///
  /// In en, this message translates to:
  /// **'The current master password is incorrect'**
  String get repoWrongMasterPassword;

  /// No description provided for @repoMasterPasswordChanged.
  ///
  /// In en, this message translates to:
  /// **'The master password has changed; authenticate again'**
  String get repoMasterPasswordChanged;

  /// No description provided for @repoProtectionChanged.
  ///
  /// In en, this message translates to:
  /// **'Protection settings or the master password have changed; authenticate again'**
  String get repoProtectionChanged;

  /// No description provided for @repoInvalidProfileName.
  ///
  /// In en, this message translates to:
  /// **'The profile name must contain 1–100 characters and no control characters'**
  String get repoInvalidProfileName;

  /// No description provided for @repoSerialProfileLimit.
  ///
  /// In en, this message translates to:
  /// **'You can save up to 100 serial profiles'**
  String get repoSerialProfileLimit;

  /// No description provided for @repoTooManySyncEntries.
  ///
  /// In en, this message translates to:
  /// **'Too many sync entries'**
  String get repoTooManySyncEntries;

  /// No description provided for @repoHostIdentityMismatch.
  ///
  /// In en, this message translates to:
  /// **'The host identity does not match'**
  String get repoHostIdentityMismatch;

  /// No description provided for @repoUnknownSyncEntry.
  ///
  /// In en, this message translates to:
  /// **'Unknown sync entry; local data will not be overwritten'**
  String get repoUnknownSyncEntry;

  /// No description provided for @repoMissingJumpHost.
  ///
  /// In en, this message translates to:
  /// **'A synced host references a missing jump host; retain that jump host or edit the host'**
  String get repoMissingJumpHost;

  /// No description provided for @repoInvalidSyncFingerprint.
  ///
  /// In en, this message translates to:
  /// **'The sync data key fingerprint has an invalid format'**
  String get repoInvalidSyncFingerprint;

  /// No description provided for @repoSyncIdentityMismatch.
  ///
  /// In en, this message translates to:
  /// **'The sync address and data key fingerprint do not match'**
  String get repoSyncIdentityMismatch;

  /// No description provided for @repoSyncPreviewOutdated.
  ///
  /// In en, this message translates to:
  /// **'Local settings have changed; generate a new sync preview'**
  String get repoSyncPreviewOutdated;

  /// No description provided for @repoMissingBackup.
  ///
  /// In en, this message translates to:
  /// **'The selected backup does not exist'**
  String get repoMissingBackup;

  /// No description provided for @repoRestorePreviewOutdated.
  ///
  /// In en, this message translates to:
  /// **'Local data, backups, or the master password have changed; preview again'**
  String get repoRestorePreviewOutdated;

  /// No description provided for @filesKeyboardShortcutsTitle.
  ///
  /// In en, this message translates to:
  /// **'File shortcuts'**
  String get filesKeyboardShortcutsTitle;

  /// No description provided for @filesKeyboardShortcutsBody.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+L  Go to the current pane\'s folder\nCtrl+F  Filter the current pane\nF5 / Ctrl+R  Refresh the current pane\nAlt+← / →  Back / forward\nAlt+↑  Parent folder\nEnter  Open focused item\nEsc  Clear filter, again returns to the file area\n\nThese apply only inside the file page; text fields keep their normal editing shortcuts.'**
  String get filesKeyboardShortcutsBody;

  /// No description provided for @filesClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get filesClose;

  /// No description provided for @filesSessionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'File session is unavailable'**
  String get filesSessionUnavailable;

  /// No description provided for @filesLinkNotOpenable.
  ///
  /// In en, this message translates to:
  /// **'Symbolic links and special files cannot be opened'**
  String get filesLinkNotOpenable;

  /// No description provided for @filesGoToDirectoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Go to directory'**
  String get filesGoToDirectoryTitle;

  /// No description provided for @filesGoToLocalTitle.
  ///
  /// In en, this message translates to:
  /// **'Go to local folder'**
  String get filesGoToLocalTitle;

  /// No description provided for @filesFilterRemoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter current folder'**
  String get filesFilterRemoteTitle;

  /// No description provided for @filesFilterLocalTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter local folder'**
  String get filesFilterLocalTitle;

  /// No description provided for @filesOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed. Check permissions, the name, or the connection.'**
  String get filesOperationFailed;

  /// No description provided for @filesConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Target file already exists'**
  String get filesConflictTitle;

  /// No description provided for @filesConflictBody.
  ///
  /// In en, this message translates to:
  /// **'{name}\nThe existing file will be kept.'**
  String filesConflictBody(String name);

  /// No description provided for @filesSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get filesSkip;

  /// No description provided for @filesKeepBoth.
  ///
  /// In en, this message translates to:
  /// **'Keep both'**
  String get filesKeepBoth;

  /// No description provided for @filesLocalTab.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get filesLocalTab;

  /// No description provided for @filesRemoteTab.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get filesRemoteTab;

  /// No description provided for @filesLocalPaneTitle.
  ///
  /// In en, this message translates to:
  /// **'Local files'**
  String get filesLocalPaneTitle;

  /// No description provided for @filesRemotePaneTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote files'**
  String get filesRemotePaneTitle;

  /// No description provided for @filesChooseLocalFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose local folder'**
  String get filesChooseLocalFolder;

  /// No description provided for @filesCopyLocalPath.
  ///
  /// In en, this message translates to:
  /// **'Copy local path'**
  String get filesCopyLocalPath;

  /// No description provided for @filesGoToLocalDirectory.
  ///
  /// In en, this message translates to:
  /// **'Go to local directory'**
  String get filesGoToLocalDirectory;

  /// No description provided for @filesBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get filesBack;

  /// No description provided for @filesForward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get filesForward;

  /// No description provided for @filesParent.
  ///
  /// In en, this message translates to:
  /// **'Parent folder'**
  String get filesParent;

  /// No description provided for @filesRefreshLocal.
  ///
  /// In en, this message translates to:
  /// **'Refresh local folder'**
  String get filesRefreshLocal;

  /// No description provided for @filesUploadSelected.
  ///
  /// In en, this message translates to:
  /// **'Upload selected'**
  String get filesUploadSelected;

  /// No description provided for @filesFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filesFilter;

  /// No description provided for @filesLocalBrowserOptions.
  ///
  /// In en, this message translates to:
  /// **'Local browse options'**
  String get filesLocalBrowserOptions;

  /// No description provided for @filesChooseFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get filesChooseFolder;

  /// No description provided for @filesInitialDirectory.
  ///
  /// In en, this message translates to:
  /// **'Initial directory'**
  String get filesInitialDirectory;

  /// No description provided for @filesSortName.
  ///
  /// In en, this message translates to:
  /// **'Sort by name'**
  String get filesSortName;

  /// No description provided for @filesSortSize.
  ///
  /// In en, this message translates to:
  /// **'Sort by size'**
  String get filesSortSize;

  /// No description provided for @filesSortModified.
  ///
  /// In en, this message translates to:
  /// **'Sort by modified time'**
  String get filesSortModified;

  /// No description provided for @filesSortDescending.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get filesSortDescending;

  /// No description provided for @filesShowHidden.
  ///
  /// In en, this message translates to:
  /// **'Show hidden files'**
  String get filesShowHidden;

  /// No description provided for @filesSelectAllFiles.
  ///
  /// In en, this message translates to:
  /// **'Select all files'**
  String get filesSelectAllFiles;

  /// No description provided for @filesClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get filesClearSelection;

  /// No description provided for @filesSwitchToRemote.
  ///
  /// In en, this message translates to:
  /// **'Switch to remote files'**
  String get filesSwitchToRemote;

  /// No description provided for @filesSwitchToLocal.
  ///
  /// In en, this message translates to:
  /// **'Switch to local files'**
  String get filesSwitchToLocal;

  /// No description provided for @filesKeyboardShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get filesKeyboardShortcuts;

  /// No description provided for @filesNoLocalHome.
  ///
  /// In en, this message translates to:
  /// **'Could not determine the system home folder. Choose a local folder to start browsing.'**
  String get filesNoLocalHome;

  /// No description provided for @filesNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching files'**
  String get filesNoMatches;

  /// No description provided for @filesShowHiddenHint.
  ///
  /// In en, this message translates to:
  /// **'Show hidden files in browse options.'**
  String get filesShowHiddenHint;

  /// No description provided for @filesTryOtherName.
  ///
  /// In en, this message translates to:
  /// **'Try another name or clear the filter.'**
  String get filesTryOtherName;

  /// No description provided for @filesLocalReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read local folder'**
  String get filesLocalReadFailed;

  /// No description provided for @filesReadingLocal.
  ///
  /// In en, this message translates to:
  /// **'Reading local folder…'**
  String get filesReadingLocal;

  /// No description provided for @filesLocalListHint.
  ///
  /// In en, this message translates to:
  /// **'The folder list appears when reading finishes.'**
  String get filesLocalListHint;

  /// No description provided for @filesFolderEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get filesFolderEmpty;

  /// No description provided for @filesLocalEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Local files appear here.'**
  String get filesLocalEmptyHint;

  /// No description provided for @filesClearLocalFilter.
  ///
  /// In en, this message translates to:
  /// **'Clear local filter'**
  String get filesClearLocalFilter;

  /// No description provided for @filesItemsCount.
  ///
  /// In en, this message translates to:
  /// **'{visible} / {total} items'**
  String filesItemsCount(int visible, int total);

  /// No description provided for @filesSelectedSuffix.
  ///
  /// In en, this message translates to:
  /// **' · {count} selected'**
  String filesSelectedSuffix(int count);

  /// No description provided for @filesViewLocalError.
  ///
  /// In en, this message translates to:
  /// **'View local folder error'**
  String get filesViewLocalError;

  /// No description provided for @filesLocalFileActions.
  ///
  /// In en, this message translates to:
  /// **'Local file actions'**
  String get filesLocalFileActions;

  /// No description provided for @filesOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get filesOpen;

  /// No description provided for @filesUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get filesUpload;

  /// No description provided for @filesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get filesRefresh;

  /// No description provided for @filesNewDirectory.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get filesNewDirectory;

  /// No description provided for @filesUploadFiles.
  ///
  /// In en, this message translates to:
  /// **'Upload files'**
  String get filesUploadFiles;

  /// No description provided for @filesDownloadSelected.
  ///
  /// In en, this message translates to:
  /// **'Download selected'**
  String get filesDownloadSelected;

  /// No description provided for @filesFilterFiles.
  ///
  /// In en, this message translates to:
  /// **'Filter files'**
  String get filesFilterFiles;

  /// No description provided for @filesBrowseOptions.
  ///
  /// In en, this message translates to:
  /// **'Browse options'**
  String get filesBrowseOptions;

  /// No description provided for @filesSelectAllDownloadable.
  ///
  /// In en, this message translates to:
  /// **'Select all downloadable files'**
  String get filesSelectAllDownloadable;

  /// No description provided for @filesReconnectingHint.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting; the list refreshes once connected.'**
  String get filesReconnectingHint;

  /// No description provided for @filesDirectoryReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read folder'**
  String get filesDirectoryReadFailed;

  /// No description provided for @filesReconnectingShort.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get filesReconnectingShort;

  /// No description provided for @filesCannotReadDirectory.
  ///
  /// In en, this message translates to:
  /// **'Cannot read folder'**
  String get filesCannotReadDirectory;

  /// No description provided for @filesReconnectSession.
  ///
  /// In en, this message translates to:
  /// **'Reconnect file session'**
  String get filesReconnectSession;

  /// No description provided for @filesReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get filesReconnecting;

  /// No description provided for @filesReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get filesReconnect;

  /// No description provided for @filesViewDirectoryError.
  ///
  /// In en, this message translates to:
  /// **'View folder error'**
  String get filesViewDirectoryError;

  /// No description provided for @filesReadingDirectory.
  ///
  /// In en, this message translates to:
  /// **'Reading folder…'**
  String get filesReadingDirectory;

  /// No description provided for @filesReadingWait.
  ///
  /// In en, this message translates to:
  /// **'Please wait; the folder list appears here.'**
  String get filesReadingWait;

  /// No description provided for @filesConnectToBrowse.
  ///
  /// In en, this message translates to:
  /// **'Connect to browse remote files.'**
  String get filesConnectToBrowse;

  /// No description provided for @filesDirectoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get filesDirectoryEmpty;

  /// No description provided for @filesRemoteEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Upload files or create a folder to see them here.'**
  String get filesRemoteEmptyHint;

  /// No description provided for @filesFilterCurrent.
  ///
  /// In en, this message translates to:
  /// **'Filter current folder'**
  String get filesFilterCurrent;

  /// No description provided for @filesClearFilter.
  ///
  /// In en, this message translates to:
  /// **'Clear filter'**
  String get filesClearFilter;

  /// No description provided for @filesDirectoryType.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get filesDirectoryType;

  /// No description provided for @filesSymlinkType.
  ///
  /// In en, this message translates to:
  /// **'Symbolic link'**
  String get filesSymlinkType;

  /// No description provided for @filesFileType.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get filesFileType;

  /// No description provided for @filesOtherType.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get filesOtherType;

  /// No description provided for @filesFileActions.
  ///
  /// In en, this message translates to:
  /// **'File actions'**
  String get filesFileActions;

  /// No description provided for @filesRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get filesRename;

  /// No description provided for @filesDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get filesDelete;

  /// No description provided for @filesDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete remote item?'**
  String get filesDeleteConfirmTitle;

  /// No description provided for @filesDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get filesDownload;

  /// No description provided for @filesClearCompleted.
  ///
  /// In en, this message translates to:
  /// **'Clear completed'**
  String get filesClearCompleted;

  /// No description provided for @filesOpenQueue.
  ///
  /// In en, this message translates to:
  /// **'Open transfer queue'**
  String get filesOpenQueue;

  /// No description provided for @filesExpandQueue.
  ///
  /// In en, this message translates to:
  /// **'Expand transfer queue'**
  String get filesExpandQueue;

  /// No description provided for @filesCollapseQueue.
  ///
  /// In en, this message translates to:
  /// **'Collapse transfer queue'**
  String get filesCollapseQueue;

  /// No description provided for @filesCloseQueue.
  ///
  /// In en, this message translates to:
  /// **'Close transfer queue'**
  String get filesCloseQueue;

  /// No description provided for @filesTransferQueue.
  ///
  /// In en, this message translates to:
  /// **'Transfer queue'**
  String get filesTransferQueue;

  /// No description provided for @filesUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get filesUnknown;

  /// No description provided for @filesViewFailureReason.
  ///
  /// In en, this message translates to:
  /// **'View failure reason'**
  String get filesViewFailureReason;

  /// No description provided for @filesTransferIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Transfer incomplete'**
  String get filesTransferIncomplete;

  /// No description provided for @filesRetryHint.
  ///
  /// In en, this message translates to:
  /// **'Check the connection and file permissions, then retry.'**
  String get filesRetryHint;

  /// No description provided for @filesRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get filesRetry;

  /// No description provided for @filesCancelAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get filesCancelAction;

  /// No description provided for @filesStateQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get filesStateQueued;

  /// No description provided for @filesStateRunning.
  ///
  /// In en, this message translates to:
  /// **'Transferring'**
  String get filesStateRunning;

  /// No description provided for @filesStateComplete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get filesStateComplete;

  /// No description provided for @filesStateCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get filesStateCancelled;

  /// No description provided for @filesStateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed, retryable'**
  String get filesStateFailed;

  /// No description provided for @filesTransferProgress.
  ///
  /// In en, this message translates to:
  /// **'{state} · {current} / {total}'**
  String filesTransferProgress(String state, String current, String total);

  /// No description provided for @filesTransferFailureDetail.
  ///
  /// In en, this message translates to:
  /// **'{name}\n\n{reason}'**
  String filesTransferFailureDetail(String name, String reason);

  /// No description provided for @filesCopyRemotePath.
  ///
  /// In en, this message translates to:
  /// **'Copy remote path'**
  String get filesCopyRemotePath;

  /// No description provided for @filesGoToRemoteDirectory.
  ///
  /// In en, this message translates to:
  /// **'Go to directory'**
  String get filesGoToRemoteDirectory;

  /// No description provided for @filesUnknownSize.
  ///
  /// In en, this message translates to:
  /// **'Unknown size'**
  String get filesUnknownSize;

  /// No description provided for @filesErrorInvalidRemoteName.
  ///
  /// In en, this message translates to:
  /// **'Invalid remote file name'**
  String get filesErrorInvalidRemoteName;

  /// No description provided for @filesErrorConnectionContextExpired.
  ///
  /// In en, this message translates to:
  /// **'File connection context expired'**
  String get filesErrorConnectionContextExpired;

  /// No description provided for @filesErrorOperationContextExpired.
  ///
  /// In en, this message translates to:
  /// **'File operation context expired'**
  String get filesErrorOperationContextExpired;

  /// No description provided for @filesErrorOperationContextChanged.
  ///
  /// In en, this message translates to:
  /// **'File operation context changed; select again'**
  String get filesErrorOperationContextChanged;

  /// No description provided for @filesErrorConnectionClosed.
  ///
  /// In en, this message translates to:
  /// **'File connection has ended'**
  String get filesErrorConnectionClosed;

  /// No description provided for @filesErrorHostConfigChanged.
  ///
  /// In en, this message translates to:
  /// **'Host connection settings changed. Reopen file transfer from the host overview.'**
  String get filesErrorHostConfigChanged;

  /// No description provided for @filesErrorConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'SFTP connection failed. Check the network, credentials, and host key, then retry.'**
  String get filesErrorConnectFailed;

  /// No description provided for @filesErrorDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Connection closed before the list refreshed. Reconnect to browse again; unfinished transfers need a manual retry.'**
  String get filesErrorDisconnected;

  /// No description provided for @filesErrorInterrupted.
  ///
  /// In en, this message translates to:
  /// **'The connection was interrupted, so the transfer result is unconfirmed. Check the target file before retrying.'**
  String get filesErrorInterrupted;

  /// No description provided for @filesErrorSessionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'File session is unavailable'**
  String get filesErrorSessionUnavailable;

  /// No description provided for @filesErrorNeedReload.
  ///
  /// In en, this message translates to:
  /// **'Reload the directory first'**
  String get filesErrorNeedReload;

  /// No description provided for @filesErrorInvalidRemotePath.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid remote path'**
  String get filesErrorInvalidRemotePath;

  /// No description provided for @filesErrorDirectoryTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The directory exceeds the {max}-item limit. Open a smaller subfolder.'**
  String filesErrorDirectoryTooLarge(int max);

  /// No description provided for @filesErrorReadDirectory.
  ///
  /// In en, this message translates to:
  /// **'Could not read the target directory. Check the path and permissions ({max}-item limit). The current list was preserved.'**
  String filesErrorReadDirectory(int max);

  /// No description provided for @filesErrorPreviewSymlink.
  ///
  /// In en, this message translates to:
  /// **'Preview does not follow symbolic links'**
  String get filesErrorPreviewSymlink;

  /// No description provided for @filesErrorPreviewLimit.
  ///
  /// In en, this message translates to:
  /// **'Preview is limited to 1 MiB'**
  String get filesErrorPreviewLimit;

  /// No description provided for @filesErrorQueueFull.
  ///
  /// In en, this message translates to:
  /// **'Transfer queue is full'**
  String get filesErrorQueueFull;

  /// No description provided for @filesErrorCannotRetry.
  ///
  /// In en, this message translates to:
  /// **'This task cannot be retried'**
  String get filesErrorCannotRetry;

  /// No description provided for @filesErrorDownloadSymlink.
  ///
  /// In en, this message translates to:
  /// **'Downloads do not follow symbolic links'**
  String get filesErrorDownloadSymlink;

  /// No description provided for @filesErrorUploadChanged.
  ///
  /// In en, this message translates to:
  /// **'The local source file changed size after it was selected; upload cancelled.'**
  String get filesErrorUploadChanged;

  /// No description provided for @filesTransferLocalIo.
  ///
  /// In en, this message translates to:
  /// **'Could not read or write local files. Check the destination, permissions, or free space. Existing target files were not overwritten.'**
  String get filesTransferLocalIo;

  /// No description provided for @filesTransferMissing.
  ///
  /// In en, this message translates to:
  /// **'The remote file or folder does not exist. Refresh the folder and retry.'**
  String get filesTransferMissing;

  /// No description provided for @filesTransferAccess.
  ///
  /// In en, this message translates to:
  /// **'The remote side denied access. Check file and folder permissions.'**
  String get filesTransferAccess;

  /// No description provided for @filesTransferTimeout.
  ///
  /// In en, this message translates to:
  /// **'The transfer timed out. Check the connection and retry.'**
  String get filesTransferTimeout;

  /// No description provided for @filesTransferGeneric.
  ///
  /// In en, this message translates to:
  /// **'The transfer did not finish. Check the connection and file permissions, then retry. Existing target files were not overwritten.'**
  String get filesTransferGeneric;

  /// No description provided for @filesStatusConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get filesStatusConnecting;

  /// No description provided for @filesStatusReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting'**
  String get filesStatusReconnecting;

  /// No description provided for @filesStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get filesStatusConnected;

  /// No description provided for @filesStatusConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get filesStatusConnectFailed;

  /// No description provided for @filesStatusDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get filesStatusDisconnected;

  /// No description provided for @filesStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get filesStatusClosed;

  /// No description provided for @filesLocalErrorInvalidPath.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid local folder'**
  String get filesLocalErrorInvalidPath;

  /// No description provided for @filesLocalErrorHome.
  ///
  /// In en, this message translates to:
  /// **'Could not determine the system home folder'**
  String get filesLocalErrorHome;

  /// No description provided for @filesLocalErrorAbsolute.
  ///
  /// In en, this message translates to:
  /// **'Enter an absolute path or choose a local folder first'**
  String get filesLocalErrorAbsolute;

  /// No description provided for @filesLocalErrorUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Local file browsing is unavailable'**
  String get filesLocalErrorUnavailable;

  /// No description provided for @filesLocalErrorSymlink.
  ///
  /// In en, this message translates to:
  /// **'Symbolic-link folders are not followed'**
  String get filesLocalErrorSymlink;

  /// No description provided for @filesLocalErrorNotFolder.
  ///
  /// In en, this message translates to:
  /// **'The local folder does not exist or is unreadable'**
  String get filesLocalErrorNotFolder;

  /// No description provided for @filesLocalLimit.
  ///
  /// In en, this message translates to:
  /// **'The local folder reached the {count}-item limit; showing the first {count} items'**
  String filesLocalLimit(int count);

  /// No description provided for @filesLocalErrorRead.
  ///
  /// In en, this message translates to:
  /// **'Could not read the local folder. Check the path and permissions. The current folder was preserved.'**
  String get filesLocalErrorRead;

  /// No description provided for @filesLocalErrorStale.
  ///
  /// In en, this message translates to:
  /// **'The local file operation is no longer valid'**
  String get filesLocalErrorStale;

  /// No description provided for @filesLocalErrorSourceChanged.
  ///
  /// In en, this message translates to:
  /// **'The local source file disappeared, was replaced, or is not a regular file. Upload cancelled.'**
  String get filesLocalErrorSourceChanged;

  /// No description provided for @filesLocalTypeFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get filesLocalTypeFolder;

  /// No description provided for @filesLocalTypeFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get filesLocalTypeFile;

  /// No description provided for @filesLocalTypeLink.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get filesLocalTypeLink;

  /// No description provided for @filesLocalTypeOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get filesLocalTypeOther;

  /// No description provided for @themeSectionGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get themeSectionGeneral;

  /// No description provided for @themeSectionMcp.
  ///
  /// In en, this message translates to:
  /// **'MCP'**
  String get themeSectionMcp;

  /// No description provided for @themeSectionAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get themeSectionAppearance;

  /// No description provided for @themeSectionTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get themeSectionTerminal;

  /// No description provided for @themeSectionShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get themeSectionShortcuts;

  /// No description provided for @themeSectionSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get themeSectionSecurity;

  /// No description provided for @themeSectionSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get themeSectionSync;

  /// No description provided for @themeSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get themeSettingsTitle;

  /// No description provided for @themeBackToCategories.
  ///
  /// In en, this message translates to:
  /// **'Back to setting categories'**
  String get themeBackToCategories;

  /// No description provided for @themeSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search settings'**
  String get themeSearchHint;

  /// No description provided for @themeSettingsCategory.
  ///
  /// In en, this message translates to:
  /// **'Setting category'**
  String get themeSettingsCategory;

  /// No description provided for @themeClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get themeClose;

  /// No description provided for @themeLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get themeLanguageTitle;

  /// No description provided for @themeLanguageDescription.
  ///
  /// In en, this message translates to:
  /// **'Follow the system language or use Chinese or English.'**
  String get themeLanguageDescription;

  /// No description provided for @themeLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeLanguageSystem;

  /// No description provided for @themeLanguageChinese.
  ///
  /// In en, this message translates to:
  /// **'中文'**
  String get themeLanguageChinese;

  /// No description provided for @themeLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get themeLanguageEnglish;

  /// No description provided for @themeSearchAppearance.
  ///
  /// In en, this message translates to:
  /// **'appearance theme color presets interface font size background image URL status bar detailed hints local terminal serial language'**
  String get themeSearchAppearance;

  /// No description provided for @themeSearchTerminal.
  ///
  /// In en, this message translates to:
  /// **'terminal font size output highlighting shortcuts'**
  String get themeSearchTerminal;

  /// No description provided for @themeSearchShortcuts.
  ///
  /// In en, this message translates to:
  /// **'shortcuts keyboard hotkeys keys terminal files workspace library command palette copy paste search refresh navigation'**
  String get themeSearchShortcuts;

  /// No description provided for @themeSearchSecurity.
  ///
  /// In en, this message translates to:
  /// **'security master password lock sensitive actions host identity verification'**
  String get themeSearchSecurity;

  /// No description provided for @themeSearchSync.
  ///
  /// In en, this message translates to:
  /// **'sync WebDAV backup'**
  String get themeSearchSync;

  /// No description provided for @themeSearchMcp.
  ///
  /// In en, this message translates to:
  /// **'MCP service client agent listen approval keys screen lock'**
  String get themeSearchMcp;

  /// No description provided for @themeSearchGeneral.
  ///
  /// In en, this message translates to:
  /// **'general close window system tray repeated launch duplicate instance about version license'**
  String get themeSearchGeneral;

  /// No description provided for @themeStatusSyncLocal.
  ///
  /// In en, this message translates to:
  /// **'Connection settings are stored only on this device'**
  String get themeStatusSyncLocal;

  /// No description provided for @themeStatusSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Not saved; the previous value was restored'**
  String get themeStatusSaveFailed;

  /// No description provided for @themeStatusSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get themeStatusSaving;

  /// No description provided for @themeStatusDirty.
  ///
  /// In en, this message translates to:
  /// **'Not saved yet'**
  String get themeStatusDirty;

  /// No description provided for @themeStatusSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device'**
  String get themeStatusSaved;

  /// No description provided for @themeFontDraftTitle.
  ///
  /// In en, this message translates to:
  /// **'Font names are not saved yet'**
  String get themeFontDraftTitle;

  /// No description provided for @themeFontDraftMessage.
  ///
  /// In en, this message translates to:
  /// **'Saved settings are kept. What should happen to the font names that are not submitted?'**
  String get themeFontDraftMessage;

  /// No description provided for @themeContinueEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get themeContinueEditing;

  /// No description provided for @themeDiscardDraft.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved changes'**
  String get themeDiscardDraft;

  /// No description provided for @themeSaveAndClose.
  ///
  /// In en, this message translates to:
  /// **'Save and close'**
  String get themeSaveAndClose;

  /// No description provided for @themeUiFontFallback.
  ///
  /// In en, this message translates to:
  /// **'Interface font “{family}”: the system may not resolve it. If unavailable, the system interface font is used.'**
  String themeUiFontFallback(String family);

  /// No description provided for @themeTerminalFontFallback.
  ///
  /// In en, this message translates to:
  /// **'Terminal font “{family}”: the system may not resolve it. If unavailable, the system monospace font is used.'**
  String themeTerminalFontFallback(String family);

  /// No description provided for @themeVerifyMasterPassword.
  ///
  /// In en, this message translates to:
  /// **'Verify current master password'**
  String get themeVerifyMasterPassword;

  /// No description provided for @themeMasterPasswordIncorrect.
  ///
  /// In en, this message translates to:
  /// **'Master password is incorrect'**
  String get themeMasterPasswordIncorrect;

  /// No description provided for @themeSetMasterPasswordPrompt.
  ///
  /// In en, this message translates to:
  /// **'Set a master password (at least 8 characters)'**
  String get themeSetMasterPasswordPrompt;

  /// No description provided for @themeConfirmMasterPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter the master password again'**
  String get themeConfirmMasterPassword;

  /// No description provided for @themeMasterPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'The passwords do not match'**
  String get themeMasterPasswordMismatch;

  /// No description provided for @themeMasterPasswordSetupFailed.
  ///
  /// In en, this message translates to:
  /// **'Master password setup did not finish. Check the password length and sync status.'**
  String get themeMasterPasswordSetupFailed;

  /// No description provided for @themeVerifyMasterPasswordToChangeStartup.
  ///
  /// In en, this message translates to:
  /// **'Verify the master password to change startup protection'**
  String get themeVerifyMasterPasswordToChangeStartup;

  /// No description provided for @themeStartupProtectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Startup protection was not changed. Check the master password or reopen settings.'**
  String get themeStartupProtectionFailed;

  /// No description provided for @themeResetAppearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset appearance and terminal?'**
  String get themeResetAppearanceTitle;

  /// No description provided for @themeResetAppearanceMessage.
  ///
  /// In en, this message translates to:
  /// **'Only the theme preset, interface font, and terminal font and size are reset. Security, sync, hosts, and credentials are unchanged.'**
  String get themeResetAppearanceMessage;

  /// No description provided for @themeResetAppearanceButton.
  ///
  /// In en, this message translates to:
  /// **'Reset appearance and terminal'**
  String get themeResetAppearanceButton;

  /// No description provided for @themeCloseWindowTitle.
  ///
  /// In en, this message translates to:
  /// **'Closing the window'**
  String get themeCloseWindowTitle;

  /// No description provided for @themeCloseWindowDescription.
  ///
  /// In en, this message translates to:
  /// **'Desktop only. When enabled and the system tray is available, closing the window hides it to the tray and MCP keeps running.'**
  String get themeCloseWindowDescription;

  /// No description provided for @themeKeepInTray.
  ///
  /// In en, this message translates to:
  /// **'Keep running in the system tray after closing'**
  String get themeKeepInTray;

  /// No description provided for @themeKeepInTrayOn.
  ///
  /// In en, this message translates to:
  /// **'Closing only hides the window. Choose Quit from the tray menu to end the app.'**
  String get themeKeepInTrayOn;

  /// No description provided for @themeKeepInTrayOff.
  ///
  /// In en, this message translates to:
  /// **'Closing the window exits the app.'**
  String get themeKeepInTrayOff;

  /// No description provided for @themeTraySettingsFailed.
  ///
  /// In en, this message translates to:
  /// **'Tray setting was not saved; the previous value was restored'**
  String get themeTraySettingsFailed;

  /// No description provided for @themeStartupTitle.
  ///
  /// In en, this message translates to:
  /// **'Start at login'**
  String get themeStartupTitle;

  /// No description provided for @themeStartupDescription.
  ///
  /// In en, this message translates to:
  /// **'Desktop only. Start salp automatically after you sign in.'**
  String get themeStartupDescription;

  /// No description provided for @themeLaunchOnStartup.
  ///
  /// In en, this message translates to:
  /// **'Start salp when I sign in'**
  String get themeLaunchOnStartup;

  /// No description provided for @themeLaunchOnStartupOn.
  ///
  /// In en, this message translates to:
  /// **'A startup entry exists for the current user.'**
  String get themeLaunchOnStartupOn;

  /// No description provided for @themeLaunchOnStartupOff.
  ///
  /// In en, this message translates to:
  /// **'salp does not start with the system.'**
  String get themeLaunchOnStartupOff;

  /// No description provided for @themeSilentStartup.
  ///
  /// In en, this message translates to:
  /// **'Start silently'**
  String get themeSilentStartup;

  /// No description provided for @themeSilentStartupOn.
  ///
  /// In en, this message translates to:
  /// **'Start hidden in the system tray; use the tray menu to show the window again.'**
  String get themeSilentStartupOn;

  /// No description provided for @themeSilentStartupOff.
  ///
  /// In en, this message translates to:
  /// **'Show the main window on startup.'**
  String get themeSilentStartupOff;

  /// No description provided for @themeSilentStartupRequires.
  ///
  /// In en, this message translates to:
  /// **'Enable “Start salp when I sign in” first.'**
  String get themeSilentStartupRequires;

  /// No description provided for @themeStartupSettingsFailed.
  ///
  /// In en, this message translates to:
  /// **'Startup setting was not saved; the previous value was restored'**
  String get themeStartupSettingsFailed;

  /// No description provided for @themeDuplicateLaunchTitle.
  ///
  /// In en, this message translates to:
  /// **'Repeated launches'**
  String get themeDuplicateLaunchTitle;

  /// No description provided for @themeDuplicateLaunchDescription.
  ///
  /// In en, this message translates to:
  /// **'Launching salp again does not start a second process; the existing instance handles the request.'**
  String get themeDuplicateLaunchDescription;

  /// No description provided for @themeDuplicateLaunchRemember.
  ///
  /// In en, this message translates to:
  /// **'Remember my choice next time'**
  String get themeDuplicateLaunchRemember;

  /// No description provided for @themeDuplicateLaunchRememberOn.
  ///
  /// In en, this message translates to:
  /// **'Launching while hidden in the tray performs the action chosen in the previous prompt.'**
  String get themeDuplicateLaunchRememberOn;

  /// No description provided for @themeDuplicateLaunchRememberOff.
  ///
  /// In en, this message translates to:
  /// **'Launching while hidden in the tray shows the prompt.'**
  String get themeDuplicateLaunchRememberOff;

  /// No description provided for @themeDuplicateLaunchSettingsFailed.
  ///
  /// In en, this message translates to:
  /// **'Repeated-launch setting was not saved; the previous value was restored'**
  String get themeDuplicateLaunchSettingsFailed;

  /// No description provided for @themeAboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About salp'**
  String get themeAboutTitle;

  /// No description provided for @themeAboutDescription.
  ///
  /// In en, this message translates to:
  /// **'Cross-platform SSH and remote access workbench'**
  String get themeAboutDescription;

  /// No description provided for @themeVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get themeVersion;

  /// No description provided for @themeOpenSourceLicense.
  ///
  /// In en, this message translates to:
  /// **'Open-source license'**
  String get themeOpenSourceLicense;

  /// No description provided for @themeThirdPartyLicenses.
  ///
  /// In en, this message translates to:
  /// **'Third-party licenses'**
  String get themeThirdPartyLicenses;

  /// No description provided for @themeMonospaceFontName.
  ///
  /// In en, this message translates to:
  /// **'Monospace font name'**
  String get themeMonospaceFontName;

  /// No description provided for @themeUiFontName.
  ///
  /// In en, this message translates to:
  /// **'Interface font name'**
  String get themeUiFontName;

  /// No description provided for @themeFontHint.
  ///
  /// In en, this message translates to:
  /// **'System default · choose a system font'**
  String get themeFontHint;

  /// No description provided for @themeChooseSystemFont.
  ///
  /// In en, this message translates to:
  /// **'Choose system font'**
  String get themeChooseSystemFont;

  /// No description provided for @themeSaveFont.
  ///
  /// In en, this message translates to:
  /// **'Save font'**
  String get themeSaveFont;

  /// No description provided for @themeColorPresets.
  ///
  /// In en, this message translates to:
  /// **'Color presets'**
  String get themeColorPresets;

  /// No description provided for @themeColorPresetsDescription.
  ///
  /// In en, this message translates to:
  /// **'Appearance preferences are stored only on this device.'**
  String get themeColorPresetsDescription;

  /// No description provided for @themeMode.
  ///
  /// In en, this message translates to:
  /// **'Interface theme'**
  String get themeMode;

  /// No description provided for @themeModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Changes the app interface. Terminals keep the selected palette.'**
  String get themeModeDescription;

  /// No description provided for @themeModeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeModeLight;

  /// No description provided for @themeModeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeModeDark;

  /// No description provided for @themeModeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeModeSystem;

  /// No description provided for @themePresetCarbonOrange.
  ///
  /// In en, this message translates to:
  /// **'Carbon orange'**
  String get themePresetCarbonOrange;

  /// No description provided for @themePresetGraphiteTeal.
  ///
  /// In en, this message translates to:
  /// **'Graphite teal'**
  String get themePresetGraphiteTeal;

  /// No description provided for @themePresetTermiusBlueGray.
  ///
  /// In en, this message translates to:
  /// **'Termius blue gray'**
  String get themePresetTermiusBlueGray;

  /// No description provided for @themePresetNocturneAmber.
  ///
  /// In en, this message translates to:
  /// **'Nocturne amber'**
  String get themePresetNocturneAmber;

  /// No description provided for @themePresetSlateAzure.
  ///
  /// In en, this message translates to:
  /// **'Slate azure'**
  String get themePresetSlateAzure;

  /// No description provided for @themeInterfaceText.
  ///
  /// In en, this message translates to:
  /// **'Interface text'**
  String get themeInterfaceText;

  /// No description provided for @themeInterfaceFont.
  ///
  /// In en, this message translates to:
  /// **'Interface font'**
  String get themeInterfaceFont;

  /// No description provided for @themeInterfaceFontDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose a system font and preview it, or enter an existing font name.'**
  String get themeInterfaceFontDescription;

  /// No description provided for @themeInterfaceFontSize.
  ///
  /// In en, this message translates to:
  /// **'Interface font size'**
  String get themeInterfaceFontSize;

  /// No description provided for @themeUiFontPreview.
  ///
  /// In en, this message translates to:
  /// **'Connect your workspace The quick brown fox jumps over the lazy dog 我可以吞下玻璃而不伤身体 Aa 0123456789'**
  String get themeUiFontPreview;

  /// No description provided for @themeStatusBar.
  ///
  /// In en, this message translates to:
  /// **'Status bar'**
  String get themeStatusBar;

  /// No description provided for @themeStatusBarDescription.
  ///
  /// In en, this message translates to:
  /// **'Controls how much information the workbench status bar shows.'**
  String get themeStatusBarDescription;

  /// No description provided for @themeShowStatusBarHints.
  ///
  /// In en, this message translates to:
  /// **'Show detailed hints'**
  String get themeShowStatusBarHints;

  /// No description provided for @themeShowStatusBarHintsDescription.
  ///
  /// In en, this message translates to:
  /// **'Shows resource probe metrics, retry and host or script counts, and labels the local terminal and serial entries.'**
  String get themeShowStatusBarHintsDescription;

  /// No description provided for @themeTerminalText.
  ///
  /// In en, this message translates to:
  /// **'Terminal text'**
  String get themeTerminalText;

  /// No description provided for @themeTerminalTextDescription.
  ///
  /// In en, this message translates to:
  /// **'Independent from interface text and applied to terminals and the preview.'**
  String get themeTerminalTextDescription;

  /// No description provided for @themeTerminalFont.
  ///
  /// In en, this message translates to:
  /// **'Terminal font'**
  String get themeTerminalFont;

  /// No description provided for @themeTerminalFontDescription.
  ///
  /// In en, this message translates to:
  /// **'A monospaced font is recommended.'**
  String get themeTerminalFontDescription;

  /// No description provided for @themeTerminalFontSize.
  ///
  /// In en, this message translates to:
  /// **'Terminal font size'**
  String get themeTerminalFontSize;

  /// No description provided for @themeOutputHighlighting.
  ///
  /// In en, this message translates to:
  /// **'Output highlighting'**
  String get themeOutputHighlighting;

  /// No description provided for @themeTerminalRuleHighlighting.
  ///
  /// In en, this message translates to:
  /// **'Terminal rule highlighting'**
  String get themeTerminalRuleHighlighting;

  /// No description provided for @themeTerminalRuleHighlightingDescription.
  ///
  /// In en, this message translates to:
  /// **'Literal or regular expression · ANSI colors take priority'**
  String get themeTerminalRuleHighlightingDescription;

  /// No description provided for @themeEditHighlightRules.
  ///
  /// In en, this message translates to:
  /// **'Edit highlighting rules'**
  String get themeEditHighlightRules;

  /// No description provided for @themeTerminalSettings.
  ///
  /// In en, this message translates to:
  /// **'Terminal settings'**
  String get themeTerminalSettings;

  /// No description provided for @themeTerminalSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Keep terminal input and reconnect behavior close to the active shell.'**
  String get themeTerminalSettingsDescription;

  /// No description provided for @themeAutocomplete.
  ///
  /// In en, this message translates to:
  /// **'Autocomplete (beta)'**
  String get themeAutocomplete;

  /// No description provided for @themeAutocompleteDescription.
  ///
  /// In en, this message translates to:
  /// **'Show imported local shell-history commands on demand. Selecting one inserts text only; it never runs a command.'**
  String get themeAutocompleteDescription;

  /// No description provided for @themeAutocompleteDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get themeAutocompleteDisabled;

  /// No description provided for @themeAutocompleteShellHistory.
  ///
  /// In en, this message translates to:
  /// **'Shell history'**
  String get themeAutocompleteShellHistory;

  /// No description provided for @themeAutoreconnect.
  ///
  /// In en, this message translates to:
  /// **'Autoreconnect'**
  String get themeAutoreconnect;

  /// No description provided for @themeAutoreconnectDescription.
  ///
  /// In en, this message translates to:
  /// **'Retry SSH and Mosh sessions with bounded backoff after an unexpected disconnect.'**
  String get themeAutoreconnectDescription;

  /// No description provided for @themeImportShellHistory.
  ///
  /// In en, this message translates to:
  /// **'Import shell history'**
  String get themeImportShellHistory;

  /// No description provided for @themeImportShellHistoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Store a bounded, encrypted local copy of a user-selected Bash or Zsh history file.'**
  String get themeImportShellHistoryDescription;

  /// No description provided for @themeImportShellHistoryButton.
  ///
  /// In en, this message translates to:
  /// **'Choose history file'**
  String get themeImportShellHistoryButton;

  /// No description provided for @themeImportShellHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No usable commands were found in that file.'**
  String get themeImportShellHistoryEmpty;

  /// No description provided for @themeImportShellHistoryFailed.
  ///
  /// In en, this message translates to:
  /// **'Shell history could not be imported.'**
  String get themeImportShellHistoryFailed;

  /// No description provided for @themeCopyOnSelect.
  ///
  /// In en, this message translates to:
  /// **'Select text to copy'**
  String get themeCopyOnSelect;

  /// No description provided for @themeCopyOnSelectDescription.
  ///
  /// In en, this message translates to:
  /// **'Copy a terminal selection immediately when it is completed.'**
  String get themeCopyOnSelectDescription;

  /// No description provided for @themeRightClickPaste.
  ///
  /// In en, this message translates to:
  /// **'Right click to paste'**
  String get themeRightClickPaste;

  /// No description provided for @themeRightClickPasteDescription.
  ///
  /// In en, this message translates to:
  /// **'Paste clipboard text directly on a terminal right click.'**
  String get themeRightClickPasteDescription;

  /// No description provided for @themeBellSound.
  ///
  /// In en, this message translates to:
  /// **'Bell sound'**
  String get themeBellSound;

  /// No description provided for @themeBellSoundDescription.
  ///
  /// In en, this message translates to:
  /// **'Play the platform alert sound when the shell rings the terminal bell.'**
  String get themeBellSoundDescription;

  /// No description provided for @themeBrightBold.
  ///
  /// In en, this message translates to:
  /// **'Use bright colours for bold text'**
  String get themeBrightBold;

  /// No description provided for @themeBrightBoldDescription.
  ///
  /// In en, this message translates to:
  /// **'Render ANSI bold colours with the bright variant.'**
  String get themeBrightBoldDescription;

  /// No description provided for @themeTerminalEmulation.
  ///
  /// In en, this message translates to:
  /// **'Terminal emulation type'**
  String get themeTerminalEmulation;

  /// No description provided for @themeTerminalEmulationDescription.
  ///
  /// In en, this message translates to:
  /// **'Advertise this terminal type to SSH PTY sessions.'**
  String get themeTerminalEmulationDescription;

  /// No description provided for @themeAutocompleteShortcut.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + Space'**
  String get themeAutocompleteShortcut;

  /// No description provided for @themeAutocompleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Shell history suggestions'**
  String get themeAutocompleteTitle;

  /// No description provided for @themeAutocompleteSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Filter commands'**
  String get themeAutocompleteSearchHint;

  /// No description provided for @themeAutocompleteInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get themeAutocompleteInsert;

  /// No description provided for @themeAutocompleteNoHistory.
  ///
  /// In en, this message translates to:
  /// **'Import shell history to see suggestions.'**
  String get themeAutocompleteNoHistory;

  /// No description provided for @themeImportShellHistoryDone.
  ///
  /// In en, this message translates to:
  /// **'Shell history imported.'**
  String get themeImportShellHistoryDone;

  /// No description provided for @themeShortcutPageDescription.
  ///
  /// In en, this message translates to:
  /// **'Search actions, keys, and the surface where each shortcut is active. Text fields and terminals keep their own input rules.'**
  String get themeShortcutPageDescription;

  /// No description provided for @themeShortcutSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search shortcuts'**
  String get themeShortcutSearchHint;

  /// No description provided for @themeShortcutClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear shortcut search'**
  String get themeShortcutClearSearch;

  /// No description provided for @themeShortcutPlatform.
  ///
  /// In en, this message translates to:
  /// **'Platform'**
  String get themeShortcutPlatform;

  /// No description provided for @themeShortcutPlatformAll.
  ///
  /// In en, this message translates to:
  /// **'All platforms'**
  String get themeShortcutPlatformAll;

  /// No description provided for @themeShortcutPlatformPc.
  ///
  /// In en, this message translates to:
  /// **'PC'**
  String get themeShortcutPlatformPc;

  /// No description provided for @themeShortcutPlatformApple.
  ///
  /// In en, this message translates to:
  /// **'macOS / iOS'**
  String get themeShortcutPlatformApple;

  /// No description provided for @themeShortcutScope.
  ///
  /// In en, this message translates to:
  /// **'Active in'**
  String get themeShortcutScope;

  /// No description provided for @themeShortcutScopeAll.
  ///
  /// In en, this message translates to:
  /// **'All surfaces'**
  String get themeShortcutScopeAll;

  /// No description provided for @themeShortcutScopeWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get themeShortcutScopeWorkspace;

  /// No description provided for @themeShortcutScopeTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get themeShortcutScopeTerminal;

  /// No description provided for @themeShortcutScopeFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get themeShortcutScopeFiles;

  /// No description provided for @themeShortcutScopeLibrary.
  ///
  /// In en, this message translates to:
  /// **'Hosts'**
  String get themeShortcutScopeLibrary;

  /// No description provided for @themeShortcutScopePalette.
  ///
  /// In en, this message translates to:
  /// **'Command palette'**
  String get themeShortcutScopePalette;

  /// No description provided for @themeShortcutGroupWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get themeShortcutGroupWorkspace;

  /// No description provided for @themeShortcutGroupTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get themeShortcutGroupTerminal;

  /// No description provided for @themeShortcutGroupFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get themeShortcutGroupFiles;

  /// No description provided for @themeShortcutGroupLibrary.
  ///
  /// In en, this message translates to:
  /// **'Hosts'**
  String get themeShortcutGroupLibrary;

  /// No description provided for @themeShortcutGroupPalette.
  ///
  /// In en, this message translates to:
  /// **'Command palette'**
  String get themeShortcutGroupPalette;

  /// No description provided for @themeShortcutActionQuickSwitch.
  ///
  /// In en, this message translates to:
  /// **'Open quick switch outside a terminal'**
  String get themeShortcutActionQuickSwitch;

  /// No description provided for @themeShortcutActionQuickSwitchGlobal.
  ///
  /// In en, this message translates to:
  /// **'Open quick switch from any workspace surface'**
  String get themeShortcutActionQuickSwitchGlobal;

  /// No description provided for @themeShortcutActionTabs.
  ///
  /// In en, this message translates to:
  /// **'Move to the previous or next tab'**
  String get themeShortcutActionTabs;

  /// No description provided for @themeShortcutActionCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy terminal selection'**
  String get themeShortcutActionCopy;

  /// No description provided for @themeShortcutActionPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste into the terminal'**
  String get themeShortcutActionPaste;

  /// No description provided for @themeShortcutActionSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all terminal output'**
  String get themeShortcutActionSelectAll;

  /// No description provided for @themeShortcutActionPasteInsert.
  ///
  /// In en, this message translates to:
  /// **'Paste into the terminal'**
  String get themeShortcutActionPasteInsert;

  /// No description provided for @themeShortcutActionSearch.
  ///
  /// In en, this message translates to:
  /// **'Open terminal output search'**
  String get themeShortcutActionSearch;

  /// No description provided for @themeShortcutActionSearchNext.
  ///
  /// In en, this message translates to:
  /// **'Move to the next terminal match'**
  String get themeShortcutActionSearchNext;

  /// No description provided for @themeShortcutActionSearchPrevious.
  ///
  /// In en, this message translates to:
  /// **'Move to the previous terminal match'**
  String get themeShortcutActionSearchPrevious;

  /// No description provided for @themeShortcutActionSearchClose.
  ///
  /// In en, this message translates to:
  /// **'Close terminal search'**
  String get themeShortcutActionSearchClose;

  /// No description provided for @themeShortcutActionFilesFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter the current file pane'**
  String get themeShortcutActionFilesFilter;

  /// No description provided for @themeShortcutActionFilesGoTo.
  ///
  /// In en, this message translates to:
  /// **'Go to the current file pane\'s folder'**
  String get themeShortcutActionFilesGoTo;

  /// No description provided for @themeShortcutActionFilesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh the current file pane'**
  String get themeShortcutActionFilesRefresh;

  /// No description provided for @themeShortcutActionFilesBack.
  ///
  /// In en, this message translates to:
  /// **'Go back in the file pane'**
  String get themeShortcutActionFilesBack;

  /// No description provided for @themeShortcutActionFilesForward.
  ///
  /// In en, this message translates to:
  /// **'Go forward in the file pane'**
  String get themeShortcutActionFilesForward;

  /// No description provided for @themeShortcutActionFilesParent.
  ///
  /// In en, this message translates to:
  /// **'Open the parent folder'**
  String get themeShortcutActionFilesParent;

  /// No description provided for @themeShortcutActionFilesOpen.
  ///
  /// In en, this message translates to:
  /// **'Open the focused file or folder'**
  String get themeShortcutActionFilesOpen;

  /// No description provided for @themeShortcutActionFilesClear.
  ///
  /// In en, this message translates to:
  /// **'Clear the file filter or leave the file pane'**
  String get themeShortcutActionFilesClear;

  /// No description provided for @themeShortcutActionLibraryOpen.
  ///
  /// In en, this message translates to:
  /// **'Open the focused host'**
  String get themeShortcutActionLibraryOpen;

  /// No description provided for @themeShortcutActionLibrarySelect.
  ///
  /// In en, this message translates to:
  /// **'Select the focused host'**
  String get themeShortcutActionLibrarySelect;

  /// No description provided for @themeShortcutActionPaletteMove.
  ///
  /// In en, this message translates to:
  /// **'Move through command palette results'**
  String get themeShortcutActionPaletteMove;

  /// No description provided for @themeShortcutActionPaletteAccept.
  ///
  /// In en, this message translates to:
  /// **'Open the selected command palette result'**
  String get themeShortcutActionPaletteAccept;

  /// No description provided for @themeShortcutActionPaletteClose.
  ///
  /// In en, this message translates to:
  /// **'Close the command palette'**
  String get themeShortcutActionPaletteClose;

  /// No description provided for @themeShortcutNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No shortcuts match this search'**
  String get themeShortcutNoMatches;

  /// No description provided for @themeCommonShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Common shortcuts'**
  String get themeCommonShortcuts;

  /// No description provided for @themeCommonShortcutsDescription.
  ///
  /// In en, this message translates to:
  /// **'Find searches only the current terminal output. Ctrl+C, Ctrl+D, and other terminal keys still go to the remote side.'**
  String get themeCommonShortcutsDescription;

  /// No description provided for @themeShortcutQuickSwitch.
  ///
  /// In en, this message translates to:
  /// **'Quickly switch host or session'**
  String get themeShortcutQuickSwitch;

  /// No description provided for @themeShortcutFindTerminal.
  ///
  /// In en, this message translates to:
  /// **'Find terminal output'**
  String get themeShortcutFindTerminal;

  /// No description provided for @themeShortcutPreviousNextTab.
  ///
  /// In en, this message translates to:
  /// **'Previous or next tab'**
  String get themeShortcutPreviousNextTab;

  /// No description provided for @themeShortcutPreviousNextMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous or next match'**
  String get themeShortcutPreviousNextMatch;

  /// No description provided for @themeShortcutCloseFind.
  ///
  /// In en, this message translates to:
  /// **'Close find and return to the terminal'**
  String get themeShortcutCloseFind;

  /// No description provided for @themeMasterPassword.
  ///
  /// In en, this message translates to:
  /// **'Master password'**
  String get themeMasterPassword;

  /// No description provided for @themeMasterPasswordDescription.
  ///
  /// In en, this message translates to:
  /// **'Local data is always encrypted. The master password protects app locking, sensitive action verification, and encrypted sync.'**
  String get themeMasterPasswordDescription;

  /// No description provided for @themeMasterPasswordIsSet.
  ///
  /// In en, this message translates to:
  /// **'Master password is set'**
  String get themeMasterPasswordIsSet;

  /// No description provided for @themeMasterPasswordNotSet.
  ///
  /// In en, this message translates to:
  /// **'No master password is set'**
  String get themeMasterPasswordNotSet;

  /// No description provided for @themeChangeMasterPassword.
  ///
  /// In en, this message translates to:
  /// **'Change master password'**
  String get themeChangeMasterPassword;

  /// No description provided for @themeSetMasterPassword.
  ///
  /// In en, this message translates to:
  /// **'Set master password'**
  String get themeSetMasterPassword;

  /// No description provided for @themeSessionLock.
  ///
  /// In en, this message translates to:
  /// **'Session lock'**
  String get themeSessionLock;

  /// No description provided for @themeSessionLockWithMaster.
  ///
  /// In en, this message translates to:
  /// **'Manual and idle locking unlock with the master password. Operating system lock protection always remains.'**
  String get themeSessionLockWithMaster;

  /// No description provided for @themeSessionLockWithoutMaster.
  ///
  /// In en, this message translates to:
  /// **'Set a master password before using manual or idle app locking. Operating system lock protection still applies.'**
  String get themeSessionLockWithoutMaster;

  /// No description provided for @themeVerifyMasterAtStartup.
  ///
  /// In en, this message translates to:
  /// **'Ask for the master password at startup'**
  String get themeVerifyMasterAtStartup;

  /// No description provided for @themeVerifyMasterAtStartupDescription.
  ///
  /// In en, this message translates to:
  /// **'When off, the system key store opens the app automatically.'**
  String get themeVerifyMasterAtStartupDescription;

  /// No description provided for @themeAutoLockAfterIdle.
  ///
  /// In en, this message translates to:
  /// **'Lock after idle'**
  String get themeAutoLockAfterIdle;

  /// No description provided for @themeAutoLockOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get themeAutoLockOff;

  /// No description provided for @themeAutoLockMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String themeAutoLockMinutes(int minutes);

  /// No description provided for @themeAutoLockFailed.
  ///
  /// In en, this message translates to:
  /// **'Auto-lock setting was not saved'**
  String get themeAutoLockFailed;

  /// No description provided for @themeSensitiveReauth.
  ///
  /// In en, this message translates to:
  /// **'Re-authentication for sensitive actions'**
  String get themeSensitiveReauth;

  /// No description provided for @themeSensitiveReauthDescription.
  ///
  /// In en, this message translates to:
  /// **'Modify credentials and host trust, reveal sensitive content, view local logs, and configure MCP permissions.'**
  String get themeSensitiveReauthDescription;

  /// No description provided for @themeVerifyByCategory.
  ///
  /// In en, this message translates to:
  /// **'Require verification by category'**
  String get themeVerifyByCategory;

  /// No description provided for @themeVerifyByCategoryWithMaster.
  ///
  /// In en, this message translates to:
  /// **'Changes require the current master password.'**
  String get themeVerifyByCategoryWithMaster;

  /// No description provided for @themeVerifyByCategoryWithoutMaster.
  ///
  /// In en, this message translates to:
  /// **'Set a master password first.'**
  String get themeVerifyByCategoryWithoutMaster;

  /// No description provided for @themeConfigureSensitiveActions.
  ///
  /// In en, this message translates to:
  /// **'Configure sensitive actions'**
  String get themeConfigureSensitiveActions;

  /// No description provided for @themeHostKeyVerification.
  ///
  /// In en, this message translates to:
  /// **'SSH host identity verification'**
  String get themeHostKeyVerification;

  /// No description provided for @themeHostKeyVerificationDescription.
  ///
  /// In en, this message translates to:
  /// **'The first connection requires checking and saving the host key. A changed key blocks the connection until it is confirmed and saved again.'**
  String get themeHostKeyVerificationDescription;

  /// No description provided for @themeDecreaseSize.
  ///
  /// In en, this message translates to:
  /// **'Decrease {label}'**
  String themeDecreaseSize(String label);

  /// No description provided for @themeIncreaseSize.
  ///
  /// In en, this message translates to:
  /// **'Increase {label}'**
  String themeIncreaseSize(String label);

  /// No description provided for @themeMcpUnavailableAndroid.
  ///
  /// In en, this message translates to:
  /// **'MCP service is not available on Android yet'**
  String get themeMcpUnavailableAndroid;

  /// No description provided for @themeMcpServiceAndClients.
  ///
  /// In en, this message translates to:
  /// **'MCP service and clients'**
  String get themeMcpServiceAndClients;

  /// No description provided for @themeManageMcp.
  ///
  /// In en, this message translates to:
  /// **'Manage MCP service and clients'**
  String get themeManageMcp;

  /// No description provided for @toolsAuthSshAgent.
  ///
  /// In en, this message translates to:
  /// **'SSH Agent'**
  String get toolsAuthSshAgent;

  /// No description provided for @toolsAuthPrivateKeyPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Private key · passphrase configured'**
  String get toolsAuthPrivateKeyPassphrase;

  /// No description provided for @toolsAuthPrivateKey.
  ///
  /// In en, this message translates to:
  /// **'Private key'**
  String get toolsAuthPrivateKey;

  /// No description provided for @toolsKeysTitle.
  ///
  /// In en, this message translates to:
  /// **'Key management'**
  String get toolsKeysTitle;

  /// No description provided for @toolsKeysSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Key-auth hosts · authentication metadata only'**
  String get toolsKeysSubtitle;

  /// No description provided for @toolsKeysDescription.
  ///
  /// In en, this message translates to:
  /// **'Review each host\'s authentication method; editing still opens the existing host editor.'**
  String get toolsKeysDescription;

  /// No description provided for @toolsKeysHostCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 host} other{{count} hosts}}'**
  String toolsKeysHostCount(int count);

  /// No description provided for @toolsUngrouped.
  ///
  /// In en, this message translates to:
  /// **'Ungrouped'**
  String get toolsUngrouped;

  /// No description provided for @toolsMetadataTitle.
  ///
  /// In en, this message translates to:
  /// **'Authentication metadata only'**
  String get toolsMetadataTitle;

  /// No description provided for @toolsKeysMetadataBody.
  ///
  /// In en, this message translates to:
  /// **'Private keys, passphrases and fingerprints are never shown here; this is not a separate key store and offers no key CRUD.'**
  String get toolsKeysMetadataBody;

  /// No description provided for @toolsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get toolsEdit;

  /// No description provided for @toolsEditHost.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String toolsEditHost(String name);

  /// No description provided for @toolsKeysEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No key-auth hosts yet'**
  String get toolsKeysEmptyTitle;

  /// No description provided for @toolsKeysEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Choose SSH Agent or import a private key in the host editor; the host label, address and authentication method will then appear here.'**
  String get toolsKeysEmptyBody;

  /// No description provided for @toolsKeysEmptyFootnote.
  ///
  /// In en, this message translates to:
  /// **'Metadata only; private keys, passphrases and fingerprints are never shown.'**
  String get toolsKeysEmptyFootnote;

  /// No description provided for @toolsKeysNoMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching key hosts'**
  String get toolsKeysNoMatchTitle;

  /// No description provided for @toolsKeysNoMatchBody.
  ///
  /// In en, this message translates to:
  /// **'“{query}” does not match a host label, address, username or group.'**
  String toolsKeysNoMatchBody(String query);

  /// No description provided for @toolsScriptsSelectToDelete.
  ///
  /// In en, this message translates to:
  /// **'Select a script to delete.'**
  String get toolsScriptsSelectToDelete;

  /// No description provided for @toolsScriptsInvalidName.
  ///
  /// In en, this message translates to:
  /// **'Enter a name; scripts may not exceed 64 KiB.'**
  String get toolsScriptsInvalidName;

  /// No description provided for @toolsScriptsDeleted.
  ///
  /// In en, this message translates to:
  /// **'Script deleted'**
  String get toolsScriptsDeleted;

  /// No description provided for @toolsScriptsSaved.
  ///
  /// In en, this message translates to:
  /// **'Script saved'**
  String get toolsScriptsSaved;

  /// No description provided for @toolsScriptsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The operation did not complete; check the content or reopen script management.'**
  String get toolsScriptsSaveFailed;

  /// No description provided for @toolsScriptsSelectTarget.
  ///
  /// In en, this message translates to:
  /// **'Select a connected terminal session.'**
  String get toolsScriptsSelectTarget;

  /// No description provided for @toolsScriptsTargetUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The selected session is disconnected or locked.'**
  String get toolsScriptsTargetUnavailable;

  /// No description provided for @toolsScriptsPasted.
  ///
  /// In en, this message translates to:
  /// **'Pasted the current preview; no Enter is appended.'**
  String get toolsScriptsPasted;

  /// No description provided for @toolsScriptsContent.
  ///
  /// In en, this message translates to:
  /// **'Script content'**
  String get toolsScriptsContent;

  /// No description provided for @toolsScriptsSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected · {name}'**
  String toolsScriptsSelected(String name);

  /// No description provided for @toolsScriptsSearch.
  ///
  /// In en, this message translates to:
  /// **'Search scripts'**
  String get toolsScriptsSearch;

  /// No description provided for @toolsScriptsNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching scripts.'**
  String get toolsScriptsNoMatches;

  /// No description provided for @toolsScriptsNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group / name'**
  String get toolsScriptsNameLabel;

  /// No description provided for @toolsScriptsNameHint.
  ///
  /// In en, this message translates to:
  /// **'maintenance / check disk'**
  String get toolsScriptsNameHint;

  /// No description provided for @toolsScriptsPreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Script preview (edit before sending)'**
  String get toolsScriptsPreviewLabel;

  /// No description provided for @toolsScriptsPreviewNote.
  ///
  /// In en, this message translates to:
  /// **'Paste sends only the current preview; if it contains newlines the remote may execute immediately. No Enter is appended.'**
  String get toolsScriptsPreviewNote;

  /// No description provided for @toolsScriptsSave.
  ///
  /// In en, this message translates to:
  /// **'Save script'**
  String get toolsScriptsSave;

  /// No description provided for @toolsScriptsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete script'**
  String get toolsScriptsDelete;

  /// No description provided for @toolsScriptsPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste to selected session'**
  String get toolsScriptsPaste;

  /// No description provided for @toolsScriptsClear.
  ///
  /// In en, this message translates to:
  /// **'Clear form'**
  String get toolsScriptsClear;

  /// No description provided for @toolsScriptsTargetTitle.
  ///
  /// In en, this message translates to:
  /// **'Paste target'**
  String get toolsScriptsTargetTitle;

  /// No description provided for @toolsScriptsTargetNote.
  ///
  /// In en, this message translates to:
  /// **'Select one connected terminal explicitly; nothing is broadcast to other sessions.'**
  String get toolsScriptsTargetNote;

  /// No description provided for @toolsScriptsTargetLabel.
  ///
  /// In en, this message translates to:
  /// **'Paste target (connected terminal)'**
  String get toolsScriptsTargetLabel;

  /// No description provided for @toolsScriptsTargetDisconnected.
  ///
  /// In en, this message translates to:
  /// **'{label} (disconnected)'**
  String toolsScriptsTargetDisconnected(String label);

  /// No description provided for @toolsScriptsNoTarget.
  ///
  /// In en, this message translates to:
  /// **'No paste target selected.'**
  String get toolsScriptsNoTarget;

  /// No description provided for @toolsScriptsDanger.
  ///
  /// In en, this message translates to:
  /// **'Risk boundary: content with newlines may still execute immediately on the remote. Paste sends only the current preview and never appends Enter.'**
  String get toolsScriptsDanger;

  /// No description provided for @toolsScriptsTitle.
  ///
  /// In en, this message translates to:
  /// **'Script management'**
  String get toolsScriptsTitle;

  /// No description provided for @toolsScriptsDescription.
  ///
  /// In en, this message translates to:
  /// **'Save reusable commands and paste them into one selected terminal.'**
  String get toolsScriptsDescription;

  /// No description provided for @scriptNew.
  ///
  /// In en, this message translates to:
  /// **'New script'**
  String get scriptNew;

  /// No description provided for @scriptEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit script'**
  String get scriptEdit;

  /// No description provided for @scriptDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved script?'**
  String get scriptDiscard;

  /// No description provided for @scriptDiscardNote.
  ///
  /// In en, this message translates to:
  /// **'Your changes have not been saved. Cancel to keep editing, or confirm to discard them.'**
  String get scriptDiscardNote;

  /// No description provided for @scriptDeleteNote.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}? Only this saved script is removed; connected terminals are unchanged.'**
  String scriptDeleteNote(String name);

  /// No description provided for @scriptNameExists.
  ///
  /// In en, this message translates to:
  /// **'This name already exists. Choose another name.'**
  String get scriptNameExists;

  /// No description provided for @scriptChanged.
  ///
  /// In en, this message translates to:
  /// **'This script changed or was deleted. Reopen it before saving.'**
  String get scriptChanged;

  /// No description provided for @toolsScriptsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 script} other{{count} scripts}}'**
  String toolsScriptsCount(int count);

  /// No description provided for @toolsLogsListFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to read the log list.'**
  String get toolsLogsListFailed;

  /// No description provided for @toolsLogsReadFailed.
  ///
  /// In en, this message translates to:
  /// **'The log cannot be read, is still being written, or authorization expired.'**
  String get toolsLogsReadFailed;

  /// No description provided for @toolsLogsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this log?'**
  String get toolsLogsDeleteTitle;

  /// No description provided for @toolsLogsDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This only deletes the selected local log; other records are untouched.'**
  String get toolsLogsDeleteBody;

  /// No description provided for @toolsLogsDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Delete failed'**
  String get toolsLogsDeleteFailed;

  /// No description provided for @toolsLogsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the log bookmark'**
  String get toolsLogsSaveFailed;

  /// No description provided for @toolsLogsExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export the log'**
  String get toolsLogsExportFailed;

  /// No description provided for @toolsLogsCommentFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the comment. Your text is kept; try again.'**
  String get toolsLogsCommentFailed;

  /// No description provided for @toolsLogsCommentTooLong.
  ///
  /// In en, this message translates to:
  /// **'Comments can contain up to 2000 characters.'**
  String get toolsLogsCommentTooLong;

  /// No description provided for @toolsLogsCommentLimit.
  ///
  /// In en, this message translates to:
  /// **'The local comment limit has been reached. Remove comments you no longer need.'**
  String get toolsLogsCommentLimit;

  /// No description provided for @toolsLogsBack.
  ///
  /// In en, this message translates to:
  /// **'Back to list'**
  String get toolsLogsBack;

  /// No description provided for @toolsAuditDescription.
  ///
  /// In en, this message translates to:
  /// **'Call metadata only: no commands, file paths, output or keys. Encrypted locally and retained for 7 days. A started record without a result means the outcome is unknown.'**
  String get toolsAuditDescription;

  /// No description provided for @toolsLogsDescription.
  ///
  /// In en, this message translates to:
  /// **'New connections are recorded automatically by default; turn this off in Log settings. Existing logs may contain raw secrets. Current policy: {policy}'**
  String toolsLogsDescription(String policy);

  /// No description provided for @toolsLogsSettings.
  ///
  /// In en, this message translates to:
  /// **'Log settings'**
  String get toolsLogsSettings;

  /// No description provided for @toolsLogsCompactEnabled.
  ///
  /// In en, this message translates to:
  /// **'New connections are recorded automatically. Logs may contain secrets.'**
  String get toolsLogsCompactEnabled;

  /// No description provided for @toolsLogsCompactDisabled.
  ///
  /// In en, this message translates to:
  /// **'Automatic recording is off. Existing logs may contain secrets.'**
  String get toolsLogsCompactDisabled;

  /// No description provided for @toolsLogsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No local logs'**
  String get toolsLogsEmpty;

  /// No description provided for @toolsLogsAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get toolsLogsAll;

  /// No description provided for @toolsLogsSavedFilter.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get toolsLogsSavedFilter;

  /// No description provided for @toolsLogsSavedOnly.
  ///
  /// In en, this message translates to:
  /// **'Saved only'**
  String get toolsLogsSavedOnly;

  /// No description provided for @toolsLogsSave.
  ///
  /// In en, this message translates to:
  /// **'Save log'**
  String get toolsLogsSave;

  /// No description provided for @toolsLogsUnsave.
  ///
  /// In en, this message translates to:
  /// **'Remove from saved logs'**
  String get toolsLogsUnsave;

  /// No description provided for @toolsLogsExport.
  ///
  /// In en, this message translates to:
  /// **'Export log'**
  String get toolsLogsExport;

  /// No description provided for @toolsLogsExported.
  ///
  /// In en, this message translates to:
  /// **'Log exported'**
  String get toolsLogsExported;

  /// No description provided for @toolsLogsReadable.
  ///
  /// In en, this message translates to:
  /// **'Readable text'**
  String get toolsLogsReadable;

  /// No description provided for @toolsLogsRaw.
  ///
  /// In en, this message translates to:
  /// **'Raw records'**
  String get toolsLogsRaw;

  /// No description provided for @toolsLogsComment.
  ///
  /// In en, this message translates to:
  /// **'Local comment'**
  String get toolsLogsComment;

  /// No description provided for @toolsLogsCommentHint.
  ///
  /// In en, this message translates to:
  /// **'Record findings, reasons for a change or follow-up work'**
  String get toolsLogsCommentHint;

  /// No description provided for @toolsLogsCommentNote.
  ///
  /// In en, this message translates to:
  /// **'Comments are encrypted on this device and not synced. Original records and exported output stay unchanged. Clear the text and save to remove a comment.'**
  String get toolsLogsCommentNote;

  /// No description provided for @toolsLogsReadableNote.
  ///
  /// In en, this message translates to:
  /// **'Terminal text · 120 columns · Last 10,000 screen lines · Export keeps the original output'**
  String get toolsLogsReadableNote;

  /// No description provided for @toolsLogsRawNote.
  ///
  /// In en, this message translates to:
  /// **'Original output with record timestamps · Export omits timestamps'**
  String get toolsLogsRawNote;

  /// No description provided for @toolsLogsReplay.
  ///
  /// In en, this message translates to:
  /// **'Replay'**
  String get toolsLogsReplay;

  /// No description provided for @toolsLogsReplayNote.
  ///
  /// In en, this message translates to:
  /// **'ANSI colors and recorded size · Legacy logs: 120 × 40 · Last 10,000 screen lines'**
  String get toolsLogsReplayNote;

  /// No description provided for @toolsLogsReplayUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This log is empty or has no valid timestamps. Use readable text or raw records.'**
  String get toolsLogsReplayUnavailable;

  /// No description provided for @toolsLogsReplayPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get toolsLogsReplayPlay;

  /// No description provided for @toolsLogsReplayPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get toolsLogsReplayPause;

  /// No description provided for @toolsLogsReplayRestart.
  ///
  /// In en, this message translates to:
  /// **'Back to start'**
  String get toolsLogsReplayRestart;

  /// No description provided for @toolsLogsReplaySpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get toolsLogsReplaySpeed;

  /// No description provided for @toolsLogsRowMeta.
  ///
  /// In en, this message translates to:
  /// **'Encrypted locally · {status} · {size} · {time}'**
  String toolsLogsRowMeta(String status, String size, String time);

  /// No description provided for @toolsLogsActive.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get toolsLogsActive;

  /// No description provided for @toolsLogsStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get toolsLogsStopped;

  /// No description provided for @toolsLogsActiveDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Stop recording before deleting an active log.'**
  String get toolsLogsActiveDeleteTooltip;

  /// No description provided for @toolsLogsDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete log'**
  String get toolsLogsDeleteTooltip;

  /// No description provided for @toolsAuditFilesNote.
  ///
  /// In en, this message translates to:
  /// **'The file list does not attach host, user or comment metadata.'**
  String get toolsAuditFilesNote;

  /// No description provided for @toolsLogsFilesNote.
  ///
  /// In en, this message translates to:
  /// **'Session details are encrypted snapshots from log creation. Legacy logs have no session details. Logs stay on this device and are not synced.'**
  String get toolsLogsFilesNote;

  /// No description provided for @toolsLogsSearch.
  ///
  /// In en, this message translates to:
  /// **'Search hosts, users, logs or comments'**
  String get toolsLogsSearch;

  /// No description provided for @toolsLogsDateFilter.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get toolsLogsDateFilter;

  /// No description provided for @toolsLogsAllDates.
  ///
  /// In en, this message translates to:
  /// **'All dates'**
  String get toolsLogsAllDates;

  /// No description provided for @toolsLogsToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get toolsLogsToday;

  /// No description provided for @toolsLogsWeek.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get toolsLogsWeek;

  /// No description provided for @toolsLogsMonth.
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get toolsLogsMonth;

  /// No description provided for @toolsLogsNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No matching logs'**
  String get toolsLogsNoMatch;

  /// No description provided for @toolsLogsLegacy.
  ///
  /// In en, this message translates to:
  /// **'Legacy log'**
  String get toolsLogsLegacy;

  /// No description provided for @toolsLogsMetadataFailed.
  ///
  /// In en, this message translates to:
  /// **'Details unreadable'**
  String get toolsLogsMetadataFailed;

  /// No description provided for @toolsLogsUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get toolsLogsUser;

  /// No description provided for @toolsLogsHost.
  ///
  /// In en, this message translates to:
  /// **'Host / session'**
  String get toolsLogsHost;

  /// No description provided for @toolsLogsStatus.
  ///
  /// In en, this message translates to:
  /// **'Status / size'**
  String get toolsLogsStatus;

  /// No description provided for @toolsLogsRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh logs'**
  String get toolsLogsRefresh;

  /// No description provided for @toolsAuditTitle.
  ///
  /// In en, this message translates to:
  /// **'Local MCP audit'**
  String get toolsAuditTitle;

  /// No description provided for @toolsLogsTitle.
  ///
  /// In en, this message translates to:
  /// **'Local encrypted logs'**
  String get toolsLogsTitle;

  /// No description provided for @toolsClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get toolsClose;

  /// No description provided for @toolsLogsAuthRequired.
  ///
  /// In en, this message translates to:
  /// **'Verify the master password before viewing local logs.'**
  String get toolsLogsAuthRequired;

  /// No description provided for @toolsLogsAuthExpired.
  ///
  /// In en, this message translates to:
  /// **'Authorization expired; verify again.'**
  String get toolsLogsAuthExpired;

  /// No description provided for @toolsLogsPanelSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted locally · Not synced · Sensitive authentication required before reading'**
  String get toolsLogsPanelSubtitle;

  /// No description provided for @toolsLogsReauthTitle.
  ///
  /// In en, this message translates to:
  /// **'Verification required'**
  String get toolsLogsReauthTitle;

  /// No description provided for @toolsLogsReauthBody.
  ///
  /// In en, this message translates to:
  /// **'Verify the master password before viewing local logs.'**
  String get toolsLogsReauthBody;

  /// No description provided for @toolsLogsVerifyAndView.
  ///
  /// In en, this message translates to:
  /// **'Verify and view'**
  String get toolsLogsVerifyAndView;

  /// No description provided for @toolsForwardingNoSessionError.
  ///
  /// In en, this message translates to:
  /// **'Select a connected SSH session.'**
  String get toolsForwardingNoSessionError;

  /// No description provided for @toolsForwardingPortError.
  ///
  /// In en, this message translates to:
  /// **'Listen port must be 0–65535; target port must be 1–65535.'**
  String get toolsForwardingPortError;

  /// No description provided for @toolsForwardingSessionLost.
  ///
  /// In en, this message translates to:
  /// **'The session disconnected; the tunnel was not kept.'**
  String get toolsForwardingSessionLost;

  /// No description provided for @toolsForwardingCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to create the tunnel; the port may be occupied or the server may refuse it.'**
  String get toolsForwardingCreateFailed;

  /// No description provided for @toolsForwardingLocal.
  ///
  /// In en, this message translates to:
  /// **'Local forwarding'**
  String get toolsForwardingLocal;

  /// No description provided for @toolsForwardingRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote forwarding'**
  String get toolsForwardingRemote;

  /// No description provided for @toolsForwardingDynamic.
  ///
  /// In en, this message translates to:
  /// **'Dynamic SOCKS5'**
  String get toolsForwardingDynamic;

  /// No description provided for @toolsForwardingListenLabel.
  ///
  /// In en, this message translates to:
  /// **'Listen port (0 = automatic)'**
  String get toolsForwardingListenLabel;

  /// No description provided for @toolsForwardingTargetHost.
  ///
  /// In en, this message translates to:
  /// **'Target host'**
  String get toolsForwardingTargetHost;

  /// No description provided for @toolsForwardingTargetPort.
  ///
  /// In en, this message translates to:
  /// **'Target port'**
  String get toolsForwardingTargetPort;

  /// No description provided for @toolsForwardingDynamicNote.
  ///
  /// In en, this message translates to:
  /// **'Dynamic mode has no target fields; binding stays on local 127.0.0.1.'**
  String get toolsForwardingDynamicNote;

  /// No description provided for @toolsForwardingRouteNote.
  ///
  /// In en, this message translates to:
  /// **'Binding stays on local 127.0.0.1; the middle route is the selected SSH session.'**
  String get toolsForwardingRouteNote;

  /// No description provided for @toolsForwardingCreating.
  ///
  /// In en, this message translates to:
  /// **'Creating…'**
  String get toolsForwardingCreating;

  /// No description provided for @toolsForwardingCreate.
  ///
  /// In en, this message translates to:
  /// **'Create tunnel'**
  String get toolsForwardingCreate;

  /// No description provided for @toolsForwardingDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'SSH tunnels'**
  String get toolsForwardingDialogTitle;

  /// No description provided for @toolsForwardingRunning.
  ///
  /// In en, this message translates to:
  /// **'Running tunnels'**
  String get toolsForwardingRunning;

  /// No description provided for @toolsForwardingDialogNote.
  ///
  /// In en, this message translates to:
  /// **'Each row closes only its running tunnel; nothing is saved as a forwarding profile.'**
  String get toolsForwardingDialogNote;

  /// No description provided for @toolsForwardingDialogEmpty.
  ///
  /// In en, this message translates to:
  /// **'This session has no running tunnels.'**
  String get toolsForwardingDialogEmpty;

  /// No description provided for @toolsForwardingCloseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close tunnel'**
  String get toolsForwardingCloseTooltip;

  /// No description provided for @toolsForwardingEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No SSH session available'**
  String get toolsForwardingEmptyTitle;

  /// No description provided for @toolsForwardingEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Port forwarding only uses already connected SSH sessions; no connection is started automatically.'**
  String get toolsForwardingEmptyBody;

  /// No description provided for @toolsForwardingGoHosts.
  ///
  /// In en, this message translates to:
  /// **'Go to hosts'**
  String get toolsForwardingGoHosts;

  /// No description provided for @toolsForwardingCreatorTitle.
  ///
  /// In en, this message translates to:
  /// **'Create for current session'**
  String get toolsForwardingCreatorTitle;

  /// No description provided for @toolsForwardingCreatorNote.
  ///
  /// In en, this message translates to:
  /// **'Only a connected SSH session can originate a tunnel; the middle route is that session.'**
  String get toolsForwardingCreatorNote;

  /// No description provided for @toolsForwardingSessionHint.
  ///
  /// In en, this message translates to:
  /// **'Select a connected SSH session'**
  String get toolsForwardingSessionHint;

  /// No description provided for @toolsForwardingSessionItem.
  ///
  /// In en, this message translates to:
  /// **'{title} · SSH · Connected'**
  String toolsForwardingSessionItem(String title);

  /// No description provided for @toolsForwardingRunningCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 running} other{{count} running}}'**
  String toolsForwardingRunningCount(int count);

  /// No description provided for @toolsForwardingRunningNote.
  ///
  /// In en, this message translates to:
  /// **'Each row keeps its source session; close ends only that running tunnel.'**
  String get toolsForwardingRunningNote;

  /// No description provided for @toolsForwardingRunningEmpty.
  ///
  /// In en, this message translates to:
  /// **'No running tunnels.'**
  String get toolsForwardingRunningEmpty;

  /// No description provided for @toolsForwardingSource.
  ///
  /// In en, this message translates to:
  /// **'Source {title} · {status}'**
  String toolsForwardingSource(String title, String status);

  /// No description provided for @toolsForwardingConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get toolsForwardingConnected;

  /// No description provided for @toolsForwardingSessionEnded.
  ///
  /// In en, this message translates to:
  /// **'Session ended'**
  String get toolsForwardingSessionEnded;

  /// No description provided for @toolsForwardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Port forwarding'**
  String get toolsForwardingTitle;

  /// No description provided for @toolsForwardingDescription.
  ///
  /// In en, this message translates to:
  /// **'Aggregates current SSH sessions; no persistent forwarding profile is saved.'**
  String get toolsForwardingDescription;

  /// No description provided for @toolsForwardingSummary.
  ///
  /// In en, this message translates to:
  /// **'{sessions} sessions · {running} running'**
  String toolsForwardingSummary(int sessions, int running);

  /// No description provided for @toolsKnownUnknownAlgorithm.
  ///
  /// In en, this message translates to:
  /// **'Unknown algorithm'**
  String get toolsKnownUnknownAlgorithm;

  /// No description provided for @toolsKnownCopied.
  ///
  /// In en, this message translates to:
  /// **'Public fingerprint copied.'**
  String get toolsKnownCopied;

  /// No description provided for @toolsKnownRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove known-host trust?'**
  String get toolsKnownRemoveTitle;

  /// No description provided for @toolsKnownRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the trust record for {endpoint} ({algorithm}).\nThe next connection to that endpoint will ask for trust again.'**
  String toolsKnownRemoveBody(String endpoint, String algorithm);

  /// No description provided for @toolsKnownRemoved.
  ///
  /// In en, this message translates to:
  /// **'Host trust record removed.'**
  String get toolsKnownRemoved;

  /// No description provided for @toolsKnownRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove {endpoint}; the record was kept. Verify again or retry later.'**
  String toolsKnownRemoveFailed(String endpoint);

  /// No description provided for @toolsKnownTitle.
  ///
  /// In en, this message translates to:
  /// **'Known hosts'**
  String get toolsKnownTitle;

  /// No description provided for @toolsKnownSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Local trust records · Not synced'**
  String get toolsKnownSubtitle;

  /// No description provided for @toolsKnownDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage the SSH server fingerprints trusted on this device.'**
  String get toolsKnownDescription;

  /// No description provided for @toolsKnownCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 pin} other{{count} pins}}'**
  String toolsKnownCount(int count);

  /// No description provided for @toolsKnownNote.
  ///
  /// In en, this message translates to:
  /// **'A changed server key requires verification. Trust records only affect future connections and stay on this device.'**
  String get toolsKnownNote;

  /// No description provided for @knownImport.
  ///
  /// In en, this message translates to:
  /// **'Import known_hosts'**
  String get knownImport;

  /// No description provided for @knownExport.
  ///
  /// In en, this message translates to:
  /// **'Export known_hosts'**
  String get knownExport;

  /// No description provided for @knownExportFiltered.
  ///
  /// In en, this message translates to:
  /// **'Export results'**
  String get knownExportFiltered;

  /// No description provided for @knownExportAll.
  ///
  /// In en, this message translates to:
  /// **'All known hosts on this device'**
  String get knownExportAll;

  /// No description provided for @knownExportQuery.
  ///
  /// In en, this message translates to:
  /// **'Search results for “{query}”'**
  String knownExportQuery(String query);

  /// No description provided for @knownExportSummary.
  ///
  /// In en, this message translates to:
  /// **'Public keys to export: {count}. Records skipped: {skipped}.'**
  String knownExportSummary(int count, int skipped);

  /// No description provided for @knownExportNote.
  ///
  /// In en, this message translates to:
  /// **'The OpenSSH file contains readable hostnames, ports and public keys. Store it somewhere you trust.'**
  String get knownExportNote;

  /// No description provided for @knownExportMissing.
  ///
  /// In en, this message translates to:
  /// **'Skipped records have no public key matching their trusted fingerprint. Reconnect and verify the host, or import its verified known_hosts entry, then try again.'**
  String get knownExportMissing;

  /// No description provided for @knownExportSave.
  ///
  /// In en, this message translates to:
  /// **'Save file'**
  String get knownExportSave;

  /// No description provided for @knownExportDone.
  ///
  /// In en, this message translates to:
  /// **'Exported {count} known hosts'**
  String knownExportDone(int count);

  /// No description provided for @knownExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export known_hosts. Verify authorization again and retry.'**
  String get knownExportFailed;

  /// No description provided for @knownImportPreview.
  ///
  /// In en, this message translates to:
  /// **'Import preview'**
  String get knownImportPreview;

  /// No description provided for @knownImportNote.
  ///
  /// In en, this message translates to:
  /// **'Select the server keys you have verified. Existing trust is kept unless you select its replacement. One key per endpoint can be stored.'**
  String get knownImportNote;

  /// No description provided for @knownImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read known_hosts. Choose a UTF-8 file up to 2 MiB (maximum 20,000 lines).'**
  String get knownImportFailed;

  /// No description provided for @knownImportChanged.
  ///
  /// In en, this message translates to:
  /// **'Trust records changed after this preview. Reopen the file and review again; nothing was imported.'**
  String get knownImportChanged;

  /// No description provided for @knownImportApply.
  ///
  /// In en, this message translates to:
  /// **'Import selected'**
  String get knownImportApply;

  /// No description provided for @knownImportNew.
  ///
  /// In en, this message translates to:
  /// **'New trust'**
  String get knownImportNew;

  /// No description provided for @knownImportSame.
  ///
  /// In en, this message translates to:
  /// **'Already trusted'**
  String get knownImportSame;

  /// No description provided for @knownImportConflict.
  ///
  /// In en, this message translates to:
  /// **'Different key · kept by default'**
  String get knownImportConflict;

  /// No description provided for @knownImportCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current fingerprint'**
  String get knownImportCurrent;

  /// No description provided for @knownImportIncoming.
  ///
  /// In en, this message translates to:
  /// **'Imported fingerprint'**
  String get knownImportIncoming;

  /// No description provided for @knownImportReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace selected host trust?'**
  String get knownImportReplaceTitle;

  /// No description provided for @knownImportReplaceBody.
  ///
  /// In en, this message translates to:
  /// **'The selected keys differ from the currently trusted fingerprints. Verify the imported fingerprints with the server administrator before replacing them. Only future connections are affected.'**
  String get knownImportReplaceBody;

  /// No description provided for @knownImportDone.
  ///
  /// In en, this message translates to:
  /// **'Selected host trust imported'**
  String get knownImportDone;

  /// No description provided for @knownImportSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} keys · {skipped} skipped'**
  String knownImportSummary(int count, int skipped);

  /// No description provided for @knownImportSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped lines'**
  String get knownImportSkipped;

  /// No description provided for @knownImportLine.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: {reason}'**
  String knownImportLine(int line, String reason);

  /// No description provided for @knownImportComment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get knownImportComment;

  /// No description provided for @knownImportPattern.
  ///
  /// In en, this message translates to:
  /// **'Hashed name, wildcard or negation is not supported'**
  String get knownImportPattern;

  /// No description provided for @knownImportMarker.
  ///
  /// In en, this message translates to:
  /// **'Certificate/revocation markers are not supported'**
  String get knownImportMarker;

  /// No description provided for @knownImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid endpoint or unsupported/malformed public key'**
  String get knownImportInvalid;

  /// No description provided for @knownImportDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate key'**
  String get knownImportDuplicate;

  /// No description provided for @knownDetails.
  ///
  /// In en, this message translates to:
  /// **'Host trust details'**
  String get knownDetails;

  /// No description provided for @knownDetailsEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Endpoint'**
  String get knownDetailsEndpoint;

  /// No description provided for @knownDetailsAlgorithm.
  ///
  /// In en, this message translates to:
  /// **'Key type'**
  String get knownDetailsAlgorithm;

  /// No description provided for @knownDetailsFingerprint.
  ///
  /// In en, this message translates to:
  /// **'SHA256 fingerprint'**
  String get knownDetailsFingerprint;

  /// No description provided for @toolsKnownSearch.
  ///
  /// In en, this message translates to:
  /// **'Search endpoint, algorithm or fingerprint'**
  String get toolsKnownSearch;

  /// No description provided for @toolsKnownCopyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Copy public fingerprint'**
  String get toolsKnownCopyTooltip;

  /// No description provided for @toolsKnownRemovingTooltip.
  ///
  /// In en, this message translates to:
  /// **'Removing trust record'**
  String get toolsKnownRemovingTooltip;

  /// No description provided for @toolsKnownRemoveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove trust record'**
  String get toolsKnownRemoveTooltip;

  /// No description provided for @toolsKnownNoMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching trust records'**
  String get toolsKnownNoMatchTitle;

  /// No description provided for @toolsKnownEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No known hosts yet'**
  String get toolsKnownEmptyTitle;

  /// No description provided for @toolsKnownNoMatchBody.
  ///
  /// In en, this message translates to:
  /// **'“{query}” does not match an endpoint, algorithm or fingerprint.'**
  String toolsKnownNoMatchBody(String query);

  /// No description provided for @toolsKnownEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'After you connect to a host and confirm trust, its endpoint, algorithm and SHA256 fingerprint will appear here.'**
  String get toolsKnownEmptyBody;

  /// No description provided for @toolsSensitiveCredentialEditLabel.
  ///
  /// In en, this message translates to:
  /// **'Modify credentials and host trust'**
  String get toolsSensitiveCredentialEditLabel;

  /// No description provided for @toolsSensitiveCredentialEditPrompt.
  ///
  /// In en, this message translates to:
  /// **'Verify the master password before modifying credentials or host trust'**
  String get toolsSensitiveCredentialEditPrompt;

  /// No description provided for @toolsSensitiveSecretRevealLabel.
  ///
  /// In en, this message translates to:
  /// **'Show sensitive content'**
  String get toolsSensitiveSecretRevealLabel;

  /// No description provided for @toolsSensitiveSecretRevealPrompt.
  ///
  /// In en, this message translates to:
  /// **'Verify the master password before showing sensitive content'**
  String get toolsSensitiveSecretRevealPrompt;

  /// No description provided for @toolsSensitiveLogViewLabel.
  ///
  /// In en, this message translates to:
  /// **'View local logs'**
  String get toolsSensitiveLogViewLabel;

  /// No description provided for @toolsSensitiveLogViewPrompt.
  ///
  /// In en, this message translates to:
  /// **'Verify the master password before viewing logs'**
  String get toolsSensitiveLogViewPrompt;

  /// No description provided for @toolsSensitiveMcpConfigureLabel.
  ///
  /// In en, this message translates to:
  /// **'Configure MCP permissions'**
  String get toolsSensitiveMcpConfigureLabel;

  /// No description provided for @toolsSensitiveMcpConfigurePrompt.
  ///
  /// In en, this message translates to:
  /// **'Verify the master password before configuring MCP'**
  String get toolsSensitiveMcpConfigurePrompt;

  /// Session status while a transport is opening.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get transportStatusConnecting;

  /// Connection progress step while the host identity is confirmed. Never includes the fingerprint.
  ///
  /// In en, this message translates to:
  /// **'Verifying host identity'**
  String get connectionStepVerifyingHost;

  /// Connection progress step while credentials are being verified. Never includes the credential.
  ///
  /// In en, this message translates to:
  /// **'Authenticating'**
  String get connectionStepAuthenticating;

  /// Connection progress step while the terminal or transport session opens.
  ///
  /// In en, this message translates to:
  /// **'Opening session'**
  String get connectionStepOpeningShell;

  /// Session status after the transport opens.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get transportStatusConnected;

  /// Session status after the transport ends.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get transportStatusDisconnected;

  /// Session status when opening the transport fails.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get transportStatusConnectFailed;

  /// Session status after the user closes it.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get transportStatusClosed;

  /// Status when a local terminal process cannot be started.
  ///
  /// In en, this message translates to:
  /// **'Failed to start'**
  String get transportStatusStartFailed;

  /// Status after the local terminal process exits.
  ///
  /// In en, this message translates to:
  /// **'Exited'**
  String get transportStatusExited;

  /// Connected Telnet session status.
  ///
  /// In en, this message translates to:
  /// **'Telnet · Unencrypted'**
  String get transportStatusTelnetInsecure;

  /// Connected Mosh session status.
  ///
  /// In en, this message translates to:
  /// **'Mosh · Connected'**
  String get transportStatusMoshConnected;

  /// Connected serial session status with baud rate and framing.
  ///
  /// In en, this message translates to:
  /// **'Serial · {baud} · {bits}/{stopBits}'**
  String transportStatusSerial(int baud, int bits, int stopBits);

  /// Connected VNC session without an SSH jump host.
  ///
  /// In en, this message translates to:
  /// **'VNC · Direct, unencrypted'**
  String get transportStatusVncDirect;

  /// Connected VNC session through an SSH jump host.
  ///
  /// In en, this message translates to:
  /// **'VNC · SSH tunnel'**
  String get transportStatusVncTunnel;

  /// Connected RDP session status.
  ///
  /// In en, this message translates to:
  /// **'RDP · TLS'**
  String get transportStatusRdpTls;

  /// Initial status of the scheduled host probe.
  ///
  /// In en, this message translates to:
  /// **'Waiting to start probing'**
  String get transportProbeWaitingStart;

  /// Initial status of the session status probe.
  ///
  /// In en, this message translates to:
  /// **'Waiting to sample'**
  String get transportProbeWaiting;

  /// Status while a server sample is in flight.
  ///
  /// In en, this message translates to:
  /// **'Sampling…'**
  String get transportProbeSampling;

  /// Status after a server sample produced metrics.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get transportProbeUpdated;

  /// Status after the baseline sample, before metrics exist.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the next sample'**
  String get transportProbeWaitingSample;

  /// Host probe paused and waiting for a manual retry.
  ///
  /// In en, this message translates to:
  /// **'Probing paused. Retry manually.'**
  String get transportProbePausedRetry;

  /// Host probe paused after its connection ended.
  ///
  /// In en, this message translates to:
  /// **'Probing paused. Reconnect manually.'**
  String get transportProbePausedReconnect;

  /// Probe stopped because the remote system is unsupported.
  ///
  /// In en, this message translates to:
  /// **'Resource collection is not supported on this system.'**
  String get transportProbeUnsupported;

  /// Generic paused status of the session status probe.
  ///
  /// In en, this message translates to:
  /// **'Sampling paused'**
  String get transportProbePaused;

  /// Paused session status with the failure reason.
  ///
  /// In en, this message translates to:
  /// **'{reason}; paused'**
  String transportProbePausedWith(String reason);

  /// Session sample command timed out.
  ///
  /// In en, this message translates to:
  /// **'Sampling timed out; paused'**
  String get transportProbeTimeout;

  /// Session sample returned no usable data.
  ///
  /// In en, this message translates to:
  /// **'Sample data is unavailable; paused'**
  String get transportProbeDataUnavailable;

  /// Generic session probe failure.
  ///
  /// In en, this message translates to:
  /// **'Sampling failed; paused'**
  String get transportProbeFailed;

  /// The process list is empty.
  ///
  /// In en, this message translates to:
  /// **'No processes to show'**
  String get transportProbeProcessEmpty;

  /// The Docker container list is empty.
  ///
  /// In en, this message translates to:
  /// **'No running containers'**
  String get transportProbeDockerEmpty;

  /// Probe command failed because of permissions.
  ///
  /// In en, this message translates to:
  /// **'{target} unavailable: permission denied'**
  String transportProbeUnavailablePermission(String target);

  /// Probe command could not reach the Docker daemon.
  ///
  /// In en, this message translates to:
  /// **'{target} unavailable: the Docker service is not running'**
  String transportProbeUnavailableDocker(String target);

  /// Probe command is missing on the remote host.
  ///
  /// In en, this message translates to:
  /// **'{target} unavailable: not installed or not on PATH'**
  String transportProbeUnavailableMissing(String target);

  /// Probe command failed with a remote error line.
  ///
  /// In en, this message translates to:
  /// **'{target} unavailable: {detail}'**
  String transportProbeUnavailableDetail(String target, String detail);

  /// Probe command failed without useful output.
  ///
  /// In en, this message translates to:
  /// **'{target} unavailable (exit code {code})'**
  String transportProbeUnavailableExit(String target, String code);

  /// Exit code placeholder when the command did not report one.
  ///
  /// In en, this message translates to:
  /// **'unknown'**
  String get transportProbeExitUnknown;

  /// Name of the remote process list used in probe failures.
  ///
  /// In en, this message translates to:
  /// **'Processes'**
  String get transportProbeProcessLabel;

  /// Name of the remote Docker list used in probe failures.
  ///
  /// In en, this message translates to:
  /// **'Docker'**
  String get transportProbeDockerLabel;

  /// Host probe check failed because the probe was cancelled.
  ///
  /// In en, this message translates to:
  /// **'Probing was cancelled.'**
  String get transportProbeCancelled;

  /// Background probe cannot prompt for host key verification.
  ///
  /// In en, this message translates to:
  /// **'Connect manually first and confirm the host identity.'**
  String get transportProbeManualHostKey;

  /// Background probe cannot complete interactive authentication.
  ///
  /// In en, this message translates to:
  /// **'A manual connection is required for interactive authentication.'**
  String get transportProbeManualAuth;

  /// One-line CPU and memory metric summary.
  ///
  /// In en, this message translates to:
  /// **'CPU {cpu}% · Memory {used}/{total} GiB'**
  String transportMetricsSummary(String cpu, String used, String total);

  /// Network receive and transmit rates.
  ///
  /// In en, this message translates to:
  /// **'↓ {receive} ↑ {transmit} KiB/s'**
  String transportMetricsNetwork(String receive, String transmit);

  /// Uptime with days.
  ///
  /// In en, this message translates to:
  /// **'{days}d {hours}h'**
  String transportUptimeDays(int days, int hours);

  /// Uptime with hours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String transportUptimeHours(int hours, int minutes);

  /// Uptime with minutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String transportUptimeMinutes(int minutes);

  /// Uptime with seconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String transportUptimeSeconds(int seconds);

  /// Placeholder when uptime is unknown.
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get transportUptimeUnknown;

  /// The host key was pinned but the connection must be retried.
  ///
  /// In en, this message translates to:
  /// **'Host key saved. Click Connect again.'**
  String get transportErrorHostKeySaved;

  /// Input was written before the transport attached.
  ///
  /// In en, this message translates to:
  /// **'The session is not connected yet.'**
  String get transportErrorSessionNotConnected;

  /// Closing the session log failed.
  ///
  /// In en, this message translates to:
  /// **'Could not close the log; the tail may not be saved. Recording has stopped.'**
  String get transportErrorLogCloseFailed;

  /// The session log hit its configured size cap.
  ///
  /// In en, this message translates to:
  /// **'The log reached its size limit. Recording has stopped.'**
  String get transportErrorLogSizeLimit;

  /// Writing to the session log failed.
  ///
  /// In en, this message translates to:
  /// **'Log write failed; the terminal connection was kept.'**
  String get transportErrorLogWriteFailed;

  /// The session input stream reported an error.
  ///
  /// In en, this message translates to:
  /// **'Could not read from the connection.'**
  String get transportErrorReadFailed;

  /// Sending terminal input failed.
  ///
  /// In en, this message translates to:
  /// **'Input was not accepted or its state is unknown. Check the terminal and type again.'**
  String get transportErrorInputRejected;

  /// Terminal output discarded because the locked buffer overflowed.
  ///
  /// In en, this message translates to:
  /// **'[Output exceeded the buffer limit while locked]'**
  String get transportErrorHiddenOverflow;

  /// A pending open operation was cancelled or the session was locked.
  ///
  /// In en, this message translates to:
  /// **'The connection context is no longer valid. Reconnect.'**
  String get transportErrorContextExpired;

  /// Generic SSH connection failure.
  ///
  /// In en, this message translates to:
  /// **'Connection failed. Check the address, credentials, or host key.'**
  String get transportErrorSshConnect;

  /// Generic Telnet connection failure.
  ///
  /// In en, this message translates to:
  /// **'Telnet connection failed.'**
  String get transportErrorTelnetConnect;

  /// Mosh reported a network error after connecting.
  ///
  /// In en, this message translates to:
  /// **'Mosh network error. Close and reconnect with SSH.'**
  String get transportErrorMoshNetwork;

  /// Mosh bootstrap failed.
  ///
  /// In en, this message translates to:
  /// **'Mosh failed to start. Confirm mosh-server is installed and UDP is reachable, or use SSH.'**
  String get transportErrorMoshStart;

  /// Generic serial port open failure.
  ///
  /// In en, this message translates to:
  /// **'Could not open the serial port.'**
  String get transportErrorSerialOpen;

  /// Local terminal is unavailable on Android.
  ///
  /// In en, this message translates to:
  /// **'Android does not provide a local shell.'**
  String get transportErrorLocalShellUnsupported;

  /// Generic local terminal start failure.
  ///
  /// In en, this message translates to:
  /// **'Could not open the local terminal.'**
  String get transportErrorLocalShellOpen;

  /// A session resource failed during close.
  ///
  /// In en, this message translates to:
  /// **'Some session resources failed to close; the remaining connections were still cleaned up.'**
  String get transportErrorClosePartial;

  /// Separator between accumulated session errors.
  ///
  /// In en, this message translates to:
  /// **'; '**
  String get transportErrorListSeparator;

  /// RDP open was cancelled or locked.
  ///
  /// In en, this message translates to:
  /// **'The RDP connection context is no longer valid.'**
  String get transportRdpContextExpired;

  /// No description provided for @transportRdpAuthentication.
  ///
  /// In en, this message translates to:
  /// **'RDP sign-in'**
  String get transportRdpAuthentication;

  /// No description provided for @transportRdpCredentialsPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter the missing Windows credentials for {host}. They are used for this connection only.'**
  String transportRdpCredentialsPrompt(String host);

  /// No description provided for @transportRdpAuthCancelled.
  ///
  /// In en, this message translates to:
  /// **'RDP sign-in cancelled.'**
  String get transportRdpAuthCancelled;

  /// No description provided for @transportRdpCredentialsMissing.
  ///
  /// In en, this message translates to:
  /// **'RDP sign-in requires a username and a password response.'**
  String get transportRdpCredentialsMissing;

  /// No description provided for @transportErrorRdpAuthentication.
  ///
  /// In en, this message translates to:
  /// **'RDP login failed during NLA authentication (FreeRDP {code}). Check the Windows username, domain and password; certificate confirmation does not sign you in.'**
  String transportErrorRdpAuthentication(String code);

  /// No description provided for @transportErrorRdpCertificateRejected.
  ///
  /// In en, this message translates to:
  /// **'RDP certificate was not accepted (FreeRDP {code}). The connection stopped before Windows sign-in.'**
  String transportErrorRdpCertificateRejected(String code);

  /// No description provided for @transportErrorRdpNetwork.
  ///
  /// In en, this message translates to:
  /// **'RDP server connection failed (FreeRDP {code}). Check the address, current mapped port and server availability.'**
  String transportErrorRdpNetwork(String code);

  /// The native RDP handle could not be created.
  ///
  /// In en, this message translates to:
  /// **'FreeRDP initialization failed.'**
  String get transportErrorRdpInit;

  /// Generic RDP start failure.
  ///
  /// In en, this message translates to:
  /// **'RDP could not start. Check the local FreeRDP library, jump host, and connection settings.'**
  String get transportErrorRdpStart;

  /// RDP reported a protocol failure with a FreeRDP hex code.
  ///
  /// In en, this message translates to:
  /// **'RDP connection failed (FreeRDP {code}). Check authentication, the certificate, and server settings.'**
  String transportErrorRdpConnect(String code);

  /// The VNC authentication challenge was not 16 bytes.
  ///
  /// In en, this message translates to:
  /// **'Invalid VNC challenge length.'**
  String get transportVncChallengeLength;

  /// A VNC protocol message exceeded the size cap.
  ///
  /// In en, this message translates to:
  /// **'VNC message is too large.'**
  String get transportVncMessageTooLarge;

  /// The VNC stream ended while reading.
  ///
  /// In en, this message translates to:
  /// **'VNC connection closed.'**
  String get transportVncDisconnected;

  /// The server reported an invalid framebuffer size.
  ///
  /// In en, this message translates to:
  /// **'VNC resolution exceeds the 4096×4096 limit.'**
  String get transportVncResolution;

  /// The VNC server announced an unsupported RFB version.
  ///
  /// In en, this message translates to:
  /// **'Only RFB 3.3/3.7/3.8 are supported.'**
  String get transportVncVersion;

  /// The VNC server offered no security type.
  ///
  /// In en, this message translates to:
  /// **'The VNC server rejected the connection.'**
  String get transportVncRejected;

  /// The VNC server only offers unsupported authentication.
  ///
  /// In en, this message translates to:
  /// **'The server requires unsupported TLS/VeNCrypt authentication. Configure an SSH jump host and a compatible VNC authentication method.'**
  String get transportVncTlsUnsupported;

  /// The negotiated VNC security type is not implemented.
  ///
  /// In en, this message translates to:
  /// **'Unsupported VNC authentication method.'**
  String get transportVncAuthUnsupported;

  /// The VNC server rejected the password.
  ///
  /// In en, this message translates to:
  /// **'Incorrect VNC password or authentication failed.'**
  String get transportVncAuthFailed;

  /// The VNC desktop name exceeds the size cap.
  ///
  /// In en, this message translates to:
  /// **'The VNC desktop name is too long.'**
  String get transportVncNameTooLong;

  /// A VNC framebuffer update exceeds the rectangle cap.
  ///
  /// In en, this message translates to:
  /// **'The VNC update has too many rectangles.'**
  String get transportVncTooManyRects;

  /// A VNC update rectangle exceeds the framebuffer.
  ///
  /// In en, this message translates to:
  /// **'A VNC rectangle is outside the framebuffer.'**
  String get transportVncRectBounds;

  /// A VNC copy-rectangle source exceeds the framebuffer.
  ///
  /// In en, this message translates to:
  /// **'The VNC copy region is outside the framebuffer.'**
  String get transportVncCopyBounds;

  /// The VNC server used an encoding that was not negotiated.
  ///
  /// In en, this message translates to:
  /// **'The server sent an unnegotiated VNC encoding.'**
  String get transportVncEncoding;

  /// A VNC clipboard update exceeds the size cap.
  ///
  /// In en, this message translates to:
  /// **'The VNC clipboard is too large.'**
  String get transportVncClipboardTooLarge;

  /// The VNC server sent an unrecognized message type.
  ///
  /// In en, this message translates to:
  /// **'Unknown VNC server message.'**
  String get transportVncUnknownMessage;

  /// VNC open was cancelled or locked.
  ///
  /// In en, this message translates to:
  /// **'VNC authorization is no longer valid.'**
  String get transportVncContextExpired;

  /// A VNC write was attempted after close.
  ///
  /// In en, this message translates to:
  /// **'VNC is already closed.'**
  String get transportVncClosed;

  /// Generic VNC connection failure.
  ///
  /// In en, this message translates to:
  /// **'VNC connection failed. Check the address, password, and server authentication method.'**
  String get transportErrorVncConnect;

  /// The VNC update loop ended unexpectedly.
  ///
  /// In en, this message translates to:
  /// **'The VNC connection ended or received invalid data.'**
  String get transportErrorVncEnded;

  /// Serial ports are unavailable on Android.
  ///
  /// In en, this message translates to:
  /// **'Android does not provide local serial ports.'**
  String get transportErrorSerialAndroid;

  /// The native serial library could not be opened.
  ///
  /// In en, this message translates to:
  /// **'Could not load libserialport. Install the system serial library.'**
  String get transportErrorSerialLibrary;

  /// Serial path or framing values are invalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid serial port settings.'**
  String get transportErrorSerialInvalid;

  /// libserialport returned an error code.
  ///
  /// In en, this message translates to:
  /// **'Serial operation failed ({code}). Check the device, whether it is in use, and permissions.'**
  String transportErrorSerialOperation(int code);

  /// A write was attempted after the serial port closed.
  ///
  /// In en, this message translates to:
  /// **'The serial port is closed.'**
  String get transportErrorSerialClosed;

  /// A serial write exceeds the per-write byte cap.
  ///
  /// In en, this message translates to:
  /// **'Serial input exceeds the 64 KiB limit.'**
  String get transportErrorSerialWriteLimit;

  /// The serial port closed while a write was in flight.
  ///
  /// In en, this message translates to:
  /// **'The serial port closed; the input result is unknown.'**
  String get transportErrorSerialClosedUnknown;

  /// A serial write did not finish within its deadline.
  ///
  /// In en, this message translates to:
  /// **'Serial write timed out; some data may have been sent.'**
  String get transportErrorSerialWriteTimeout;

  /// Desktop ssh-agent is unavailable on Android.
  ///
  /// In en, this message translates to:
  /// **'Android does not provide a desktop ssh-agent.'**
  String get transportErrorAgentAndroid;

  /// An ssh-agent request was empty or too large.
  ///
  /// In en, this message translates to:
  /// **'Invalid ssh-agent request length.'**
  String get transportErrorAgentLength;

  /// The ssh-agent socket path is empty.
  ///
  /// In en, this message translates to:
  /// **'SSH_AUTH_SOCK was not found. Start ssh-agent and load a key.'**
  String get transportErrorAgentSocket;

  /// The ssh-agent stream ended before a full response.
  ///
  /// In en, this message translates to:
  /// **'Incomplete ssh-agent response.'**
  String get transportErrorAgentIncomplete;

  /// The ssh-agent response exceeds the size cap.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent response is too large.'**
  String get transportErrorAgentResponseTooLarge;

  /// The ssh-agent response length field is out of range.
  ///
  /// In en, this message translates to:
  /// **'Invalid ssh-agent response length.'**
  String get transportErrorAgentResponseLength;

  /// The ssh-agent identities request was rejected.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent refused to list keys.'**
  String get transportErrorAgentListRejected;

  /// The ssh-agent key count exceeds the cap.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent has too many keys.'**
  String get transportErrorAgentTooManyKeys;

  /// The ssh-agent sign request was rejected.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent refused to sign.'**
  String get transportErrorAgentSignRejected;

  /// The ssh-agent returned a different signature type.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent signature algorithm does not match.'**
  String get transportErrorAgentAlgorithmMismatch;

  /// No usable key was found in ssh-agent.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent has no supported keys loaded.'**
  String get transportErrorAgentNoKeys;

  /// An ssh-agent response ended mid-field.
  ///
  /// In en, this message translates to:
  /// **'Agent data is truncated.'**
  String get transportErrorAgentTruncated;

  /// An ssh-agent string field exceeds the remaining data.
  ///
  /// In en, this message translates to:
  /// **'Agent field is truncated.'**
  String get transportErrorAgentFieldTruncated;

  /// The ssh-agent path is not a local Windows named pipe.
  ///
  /// In en, this message translates to:
  /// **'Windows ssh-agent accepts only a local \\\\.\\pipe\\ named pipe.'**
  String get transportErrorAgentPipePath;

  /// The local ssh-agent request cap was reached.
  ///
  /// In en, this message translates to:
  /// **'Too many ssh-agent requests. Try again shortly.'**
  String get transportErrorAgentBusy;

  /// An ssh-agent request exceeded its deadline.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent request timed out.'**
  String get transportErrorAgentTimeout;

  /// Opening the Windows ssh-agent pipe failed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to the local ssh-agent (Windows {code}). Start the OpenSSH Authentication Agent and load a key.'**
  String transportErrorAgentPipeConnect(int code);

  /// The Windows ssh-agent pipe stayed busy past the deadline.
  ///
  /// In en, this message translates to:
  /// **'The ssh-agent pipe is busy; connection timed out.'**
  String get transportErrorAgentPipeBusyTimeout;

  /// Windows event creation for overlapped IO failed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the ssh-agent pipe event.'**
  String get transportErrorAgentEvent;

  /// An overlapped Windows pipe operation failed.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent pipe read/write failed (Windows {code}).'**
  String transportErrorAgentPipeIo(int code);

  /// An overlapped pipe operation ended without a full response.
  ///
  /// In en, this message translates to:
  /// **'Incomplete ssh-agent response (Windows {code}).'**
  String transportErrorAgentPipeIncomplete(int code);

  /// A Windows pipe transfer returned no bytes or too many.
  ///
  /// In en, this message translates to:
  /// **'Incomplete ssh-agent response.'**
  String get transportErrorAgentPipeShort;

  /// Local forwarding description.
  ///
  /// In en, this message translates to:
  /// **'{listen} → {target}'**
  String transportTunnelLocal(String listen, String target);

  /// Remote forwarding description.
  ///
  /// In en, this message translates to:
  /// **'Remote {listen} → {target}'**
  String transportTunnelRemote(String listen, String target);

  /// Dynamic SOCKS5 forwarding description.
  ///
  /// In en, this message translates to:
  /// **'SOCKS5 · {listen}'**
  String transportTunnelDynamic(String listen);

  /// A remote port forward could not be established.
  ///
  /// In en, this message translates to:
  /// **'The server rejected the remote forward.'**
  String get transportErrorRemoteForwardRejected;

  /// Queued terminal input belongs to an expired context.
  ///
  /// In en, this message translates to:
  /// **'Input context is no longer valid. Type again.'**
  String get transportInputContextExpired;

  /// Terminal input queue or byte budget is full.
  ///
  /// In en, this message translates to:
  /// **'The input queue is full; this input was not accepted.'**
  String get transportInputQueueFull;

  /// A queued terminal input failed while being written.
  ///
  /// In en, this message translates to:
  /// **'Input state is unknown or no longer valid. Check the terminal and type again.'**
  String get transportInputStateUnknown;

  /// Queued terminal input invalidated by lock or close.
  ///
  /// In en, this message translates to:
  /// **'Queued input was discarded and will not be replayed.'**
  String get transportInputDiscarded;

  /// The remote sample command reported a non-Linux host.
  ///
  /// In en, this message translates to:
  /// **'Resource collection only supports Linux hosts.'**
  String get transportSampleLinuxOnly;

  /// Parsed sample had no cpu line.
  ///
  /// In en, this message translates to:
  /// **'The CPU sample is missing.'**
  String get transportSampleMissingCpu;

  /// Parsed CPU line had too few counters.
  ///
  /// In en, this message translates to:
  /// **'The CPU sample is invalid.'**
  String get transportSampleInvalidCpu;

  /// The session probe command exited non-zero without stderr.
  ///
  /// In en, this message translates to:
  /// **'Sampling command failed (exit code {code})'**
  String transportProbeCommandFailed(String code);

  /// The session status panel was disposed.
  ///
  /// In en, this message translates to:
  /// **'The status panel is closed.'**
  String get transportProbeSessionClosed;

  /// The bound terminal session cannot run commands.
  ///
  /// In en, this message translates to:
  /// **'The session is unavailable.'**
  String get transportProbeSessionUnavailable;

  /// No description provided for @workspaceLibraryTab.
  ///
  /// In en, this message translates to:
  /// **'Host library'**
  String get workspaceLibraryTab;

  /// No description provided for @workspaceHomeTab.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get workspaceHomeTab;

  /// No description provided for @workspaceHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get workspaceHomeTitle;

  /// No description provided for @workspaceHomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to a host, or resume a recent session.'**
  String get workspaceHomeSubtitle;

  /// No description provided for @workspaceNewConnection.
  ///
  /// In en, this message translates to:
  /// **'New connection'**
  String get workspaceNewConnection;

  /// No description provided for @workspaceNewConnectionHint.
  ///
  /// In en, this message translates to:
  /// **'host, host:port, user@host:port or [IPv6]'**
  String get workspaceNewConnectionHint;

  /// No description provided for @workspaceNewConnectionDraftNote.
  ///
  /// In en, this message translates to:
  /// **'Opens an unsaved draft. Nothing is saved or connected until you choose save.'**
  String get workspaceNewConnectionDraftNote;

  /// No description provided for @workspaceSearchOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'This text is not an explicit target, so it only filters saved hosts.'**
  String get workspaceSearchOnlyHint;

  /// No description provided for @workspaceSavedHosts.
  ///
  /// In en, this message translates to:
  /// **'Saved hosts'**
  String get workspaceSavedHosts;

  /// No description provided for @workspaceMatchCount.
  ///
  /// In en, this message translates to:
  /// **'{count} shown'**
  String workspaceMatchCount(int count);

  /// No description provided for @workspaceNoSavedHosts.
  ///
  /// In en, this message translates to:
  /// **'No saved hosts yet.'**
  String get workspaceNoSavedHosts;

  /// No description provided for @workspaceNoHostMatch.
  ///
  /// In en, this message translates to:
  /// **'No saved host matches this search.'**
  String get workspaceNoHostMatch;

  /// No description provided for @workspaceNoHosts.
  ///
  /// In en, this message translates to:
  /// **'This vault has no saved hosts.'**
  String get workspaceNoHosts;

  /// No description provided for @workspaceClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get workspaceClearSearch;

  /// No description provided for @workspaceLocalEntries.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get workspaceLocalEntries;

  /// No description provided for @workspaceLocalEntriesNote.
  ///
  /// In en, this message translates to:
  /// **'Does not use the vault'**
  String get workspaceLocalEntriesNote;

  /// No description provided for @workspaceLocalTerminal.
  ///
  /// In en, this message translates to:
  /// **'Local terminal'**
  String get workspaceLocalTerminal;

  /// No description provided for @workspaceSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial'**
  String get workspaceSerial;

  /// No description provided for @workspaceRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent connections'**
  String get workspaceRecent;

  /// No description provided for @workspaceRecentNote.
  ///
  /// In en, this message translates to:
  /// **'Last 50, this device only'**
  String get workspaceRecentNote;

  /// No description provided for @workspaceClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get workspaceClearHistory;

  /// No description provided for @workspaceHistoryStorage.
  ///
  /// In en, this message translates to:
  /// **'Encrypted on this device. Not synced and never reconnected automatically.'**
  String get workspaceHistoryStorage;

  /// No description provided for @workspaceNoRecent.
  ///
  /// In en, this message translates to:
  /// **'No recent connections.'**
  String get workspaceNoRecent;

  /// No description provided for @workspaceOpenRecent.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get workspaceOpenRecent;

  /// No description provided for @workspaceRemoveRecent.
  ///
  /// In en, this message translates to:
  /// **'Remove from history'**
  String get workspaceRemoveRecent;

  /// No description provided for @workspaceQuickSwitch.
  ///
  /// In en, this message translates to:
  /// **'Quick switch'**
  String get workspaceQuickSwitch;

  /// No description provided for @workspaceQuickSwitchShortcut.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+Shift+K'**
  String get workspaceQuickSwitchShortcut;

  /// No description provided for @workspaceQuickSwitchSession.
  ///
  /// In en, this message translates to:
  /// **'{status}'**
  String workspaceQuickSwitchSession(String status);

  /// No description provided for @workspaceSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get workspaceSettings;

  /// No description provided for @workspaceCloseSettings.
  ///
  /// In en, this message translates to:
  /// **'Close settings'**
  String get workspaceCloseSettings;

  /// No description provided for @workspaceSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Local preferences and sync'**
  String get workspaceSettingsSubtitle;

  /// No description provided for @workspaceStatusSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings · local preferences and sync'**
  String get workspaceStatusSettings;

  /// No description provided for @workspaceStatusHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get workspaceStatusHome;

  /// No description provided for @workspaceStatusLibrary.
  ///
  /// In en, this message translates to:
  /// **'{hosts} hosts'**
  String workspaceStatusLibrary(int hosts);

  /// No description provided for @workspaceStatusCounts.
  ///
  /// In en, this message translates to:
  /// **'{hosts} hosts · {scripts} scripts'**
  String workspaceStatusCounts(int hosts, int scripts);

  /// No description provided for @workspaceReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get workspaceReady;

  /// No description provided for @workspaceKindTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get workspaceKindTerminal;

  /// No description provided for @workspaceStatusSession.
  ///
  /// In en, this message translates to:
  /// **'{kind} · {title} · {status}'**
  String workspaceStatusSession(String kind, String title, String status);

  /// No description provided for @workspaceStatusSessionCompact.
  ///
  /// In en, this message translates to:
  /// **'{kind} · {status}'**
  String workspaceStatusSessionCompact(String kind, String status);

  /// No description provided for @workspaceProbeDisabled.
  ///
  /// In en, this message translates to:
  /// **'Probe disabled'**
  String get workspaceProbeDisabled;

  /// No description provided for @workspaceRetryProbe.
  ///
  /// In en, this message translates to:
  /// **'Retry probe'**
  String get workspaceRetryProbe;

  /// No description provided for @workspaceCloseFailed.
  ///
  /// In en, this message translates to:
  /// **'Close did not finish. Try again.'**
  String get workspaceCloseFailed;

  /// No description provided for @workspaceHistoryUnchanged.
  ///
  /// In en, this message translates to:
  /// **'History unchanged.'**
  String get workspaceHistoryUnchanged;

  /// No description provided for @workspaceCloseSplitTitle.
  ///
  /// In en, this message translates to:
  /// **'Close both sessions?'**
  String get workspaceCloseSplitTitle;

  /// No description provided for @workspaceCloseSplitBody.
  ///
  /// In en, this message translates to:
  /// **'This closes {names}.'**
  String workspaceCloseSplitBody(String names);

  /// No description provided for @workspaceSplitChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a session to split'**
  String get workspaceSplitChoose;

  /// No description provided for @workspaceSplitFromHosts.
  ///
  /// In en, this message translates to:
  /// **'Open a new session from the host library'**
  String get workspaceSplitFromHosts;

  /// No description provided for @workspacePaneSemantic.
  ///
  /// In en, this message translates to:
  /// **'{title}, {state}'**
  String workspacePaneSemantic(String title, String state);

  /// No description provided for @workspacePaneCurrent.
  ///
  /// In en, this message translates to:
  /// **'current pane'**
  String get workspacePaneCurrent;

  /// No description provided for @workspacePaneSplit.
  ///
  /// In en, this message translates to:
  /// **'split pane'**
  String get workspacePaneSplit;

  /// No description provided for @workspaceLock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get workspaceLock;

  /// No description provided for @workspaceLockApp.
  ///
  /// In en, this message translates to:
  /// **'Lock app'**
  String get workspaceLockApp;

  /// No description provided for @workspaceLockUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Set a master password to lock'**
  String get workspaceLockUnavailable;

  /// No description provided for @workspaceNavigationMenu.
  ///
  /// In en, this message translates to:
  /// **'Resource navigation'**
  String get workspaceNavigationMenu;

  /// No description provided for @workspaceHideNavigation.
  ///
  /// In en, this message translates to:
  /// **'Hide navigation'**
  String get workspaceHideNavigation;

  /// No description provided for @workspaceShowNavigation.
  ///
  /// In en, this message translates to:
  /// **'Show navigation'**
  String get workspaceShowNavigation;

  /// No description provided for @workspaceResourceHosts.
  ///
  /// In en, this message translates to:
  /// **'Hosts'**
  String get workspaceResourceHosts;

  /// No description provided for @workspaceResourceKeys.
  ///
  /// In en, this message translates to:
  /// **'Keys'**
  String get workspaceResourceKeys;

  /// No description provided for @workspaceResourceTunnels.
  ///
  /// In en, this message translates to:
  /// **'Port forwarding'**
  String get workspaceResourceTunnels;

  /// No description provided for @workspaceResourceScripts.
  ///
  /// In en, this message translates to:
  /// **'Scripts'**
  String get workspaceResourceScripts;

  /// No description provided for @workspaceResourceKnownHosts.
  ///
  /// In en, this message translates to:
  /// **'Known hosts'**
  String get workspaceResourceKnownHosts;

  /// No description provided for @workspaceResourceLogs.
  ///
  /// In en, this message translates to:
  /// **'Session logs'**
  String get workspaceResourceLogs;

  /// No description provided for @workspaceAllHosts.
  ///
  /// In en, this message translates to:
  /// **'All hosts'**
  String get workspaceAllHosts;

  /// No description provided for @workspaceImportConfig.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get workspaceImportConfig;

  /// No description provided for @workspaceNewHost.
  ///
  /// In en, this message translates to:
  /// **'New host'**
  String get workspaceNewHost;

  /// No description provided for @workspaceSearchHostsHint.
  ///
  /// In en, this message translates to:
  /// **'Search hosts'**
  String get workspaceSearchHostsHint;

  /// No description provided for @workspaceHostSearchConnect.
  ///
  /// In en, this message translates to:
  /// **'Find a host or enter ssh user@hostname…'**
  String get workspaceHostSearchConnect;

  /// No description provided for @workspaceHostSort.
  ///
  /// In en, this message translates to:
  /// **'Sort hosts'**
  String get workspaceHostSort;

  /// No description provided for @workspaceHostGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get workspaceHostGrid;

  /// No description provided for @workspaceHostList.
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get workspaceHostList;

  /// No description provided for @workspaceSftpTitle.
  ///
  /// In en, this message translates to:
  /// **'SFTP'**
  String get workspaceSftpTitle;

  /// No description provided for @workspaceSftpChooseHost.
  ///
  /// In en, this message translates to:
  /// **'Select a host for file transfer'**
  String get workspaceSftpChooseHost;

  /// No description provided for @workspaceSwitchSessions.
  ///
  /// In en, this message translates to:
  /// **'Open sessions'**
  String get workspaceSwitchSessions;

  /// No description provided for @workspaceSwitchNavigation.
  ///
  /// In en, this message translates to:
  /// **'Go to'**
  String get workspaceSwitchNavigation;

  /// No description provided for @workspaceSwitchActions.
  ///
  /// In en, this message translates to:
  /// **'Quick actions'**
  String get workspaceSwitchActions;

  /// No description provided for @keyLibraryGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate key pair'**
  String get keyLibraryGenerate;

  /// No description provided for @keyLibraryAlgorithm.
  ///
  /// In en, this message translates to:
  /// **'Key type'**
  String get keyLibraryAlgorithm;

  /// No description provided for @keyLibraryGenerateNote.
  ///
  /// In en, this message translates to:
  /// **'Generate locally and save in the encrypted vault. Add the public key to your server’s authorized_keys before connecting.'**
  String get keyLibraryGenerateNote;

  /// No description provided for @keyLibraryGenerateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not generate the key pair. Please try again.'**
  String get keyLibraryGenerateFailed;

  /// No description provided for @keyLibraryGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating and saving…'**
  String get keyLibraryGenerating;

  /// No description provided for @keyLibraryGenerateSave.
  ///
  /// In en, this message translates to:
  /// **'Generate and save'**
  String get keyLibraryGenerateSave;

  /// No description provided for @keyLibraryCopyPublic.
  ///
  /// In en, this message translates to:
  /// **'Copy public key'**
  String get keyLibraryCopyPublic;

  /// No description provided for @keyLibraryPublicCopied.
  ///
  /// In en, this message translates to:
  /// **'Public key copied'**
  String get keyLibraryPublicCopied;

  /// No description provided for @keyLibraryNew.
  ///
  /// In en, this message translates to:
  /// **'New key'**
  String get keyLibraryNew;

  /// No description provided for @keyLibraryImport.
  ///
  /// In en, this message translates to:
  /// **'Import key file'**
  String get keyLibraryImport;

  /// No description provided for @keyLibraryEdit.
  ///
  /// In en, this message translates to:
  /// **'Key details'**
  String get keyLibraryEdit;

  /// No description provided for @keyLibraryLegacy.
  ///
  /// In en, this message translates to:
  /// **'Host credentials'**
  String get keyLibraryLegacy;

  /// No description provided for @keyLibrarySaved.
  ///
  /// In en, this message translates to:
  /// **'Saved keys'**
  String get keyLibrarySaved;

  /// No description provided for @keyLibraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Keep your SSH keys in one place'**
  String get keyLibraryEmpty;

  /// No description provided for @keyLibraryNote.
  ///
  /// In en, this message translates to:
  /// **'Keys are encrypted in your vault and can be reused by multiple hosts. When vault sync is enabled, keys sync with their host references. Update other clients before syncing.'**
  String get keyLibraryNote;

  /// No description provided for @keyLibraryName.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get keyLibraryName;

  /// No description provided for @keyLibraryPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private key'**
  String get keyLibraryPrivate;

  /// No description provided for @keyLibraryReplace.
  ///
  /// In en, this message translates to:
  /// **'Replacement private key (optional)'**
  String get keyLibraryReplace;

  /// No description provided for @keyLibraryReplaceNote.
  ///
  /// In en, this message translates to:
  /// **'Leave the private key empty to keep the saved key and passphrase. Pasting or importing a new key replaces both.'**
  String get keyLibraryReplaceNote;

  /// No description provided for @keyLibraryPublic.
  ///
  /// In en, this message translates to:
  /// **'Public key'**
  String get keyLibraryPublic;

  /// No description provided for @keyLibraryReferences.
  ///
  /// In en, this message translates to:
  /// **'Host references'**
  String get keyLibraryReferences;

  /// No description provided for @keyLibraryNoReferences.
  ///
  /// In en, this message translates to:
  /// **'Not used by any hosts yet'**
  String get keyLibraryNoReferences;

  /// No description provided for @keyLibraryChoose.
  ///
  /// In en, this message translates to:
  /// **'Saved SSH key'**
  String get keyLibraryChoose;

  /// No description provided for @keyLibraryNone.
  ///
  /// In en, this message translates to:
  /// **'No saved key'**
  String get keyLibraryNone;

  /// No description provided for @keyLibraryInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a label and one valid SSH private key with its correct passphrase (maximum 1 MiB).'**
  String get keyLibraryInvalid;

  /// No description provided for @keyLibraryMissing.
  ///
  /// In en, this message translates to:
  /// **'The referenced SSH key is missing or conflicts with another authentication method. Select a valid key again.'**
  String get keyLibraryMissing;

  /// No description provided for @keyLibraryChanged.
  ///
  /// In en, this message translates to:
  /// **'This key changed or was deleted. Reopen it before saving.'**
  String get keyLibraryChanged;

  /// No description provided for @keyLibraryInUse.
  ///
  /// In en, this message translates to:
  /// **'This key is used by hosts. Remove their references before deleting it.'**
  String get keyLibraryInUse;

  /// No description provided for @keyLibraryDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete key?'**
  String get keyLibraryDelete;

  /// No description provided for @keyLibraryDeleteNote.
  ///
  /// In en, this message translates to:
  /// **'This removes the saved key from your vault. This action cannot be undone.'**
  String get keyLibraryDeleteNote;

  /// No description provided for @keyLibraryDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard key changes?'**
  String get keyLibraryDiscard;

  /// No description provided for @keyLibraryDiscardNote.
  ///
  /// In en, this message translates to:
  /// **'Your unsaved key changes will be lost.'**
  String get keyLibraryDiscardNote;

  /// No description provided for @keyLibraryImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to read the key file. Choose a UTF-8 private key file smaller than 1 MiB.'**
  String get keyLibraryImportFailed;

  /// No description provided for @forwardingRuleNew.
  ///
  /// In en, this message translates to:
  /// **'New forwarding'**
  String get forwardingRuleNew;

  /// No description provided for @forwardingWizardType.
  ///
  /// In en, this message translates to:
  /// **'Select forwarding type'**
  String get forwardingWizardType;

  /// No description provided for @forwardingWizardHost.
  ///
  /// In en, this message translates to:
  /// **'Label and SSH host'**
  String get forwardingWizardHost;

  /// No description provided for @forwardingWizardPorts.
  ///
  /// In en, this message translates to:
  /// **'Ports and destination'**
  String get forwardingWizardPorts;

  /// No description provided for @forwardingWizardReview.
  ///
  /// In en, this message translates to:
  /// **'Review forwarding rule'**
  String get forwardingWizardReview;

  /// No description provided for @forwardingWizardContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get forwardingWizardContinue;

  /// No description provided for @forwardingWizardBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get forwardingWizardBack;

  /// No description provided for @forwardingWizardSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip wizard'**
  String get forwardingWizardSkip;

  /// No description provided for @forwardingWizardOpen.
  ///
  /// In en, this message translates to:
  /// **'Open port forwarding wizard'**
  String get forwardingWizardOpen;

  /// No description provided for @forwardingWizardDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get forwardingWizardDevice;

  /// No description provided for @forwardingWizardDestination.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get forwardingWizardDestination;

  /// No description provided for @forwardingWizardLocalListen.
  ///
  /// In en, this message translates to:
  /// **'Local listen port'**
  String get forwardingWizardLocalListen;

  /// No description provided for @forwardingWizardRemoteListen.
  ///
  /// In en, this message translates to:
  /// **'SSH host listen port'**
  String get forwardingWizardRemoteListen;

  /// No description provided for @forwardingWizardLoopback.
  ///
  /// In en, this message translates to:
  /// **'Listen on 127.0.0.1; use 0 to assign a port'**
  String get forwardingWizardLoopback;

  /// No description provided for @forwardingWizardAutomatic.
  ///
  /// In en, this message translates to:
  /// **'127.0.0.1 · Port assigned on start'**
  String get forwardingWizardAutomatic;

  /// No description provided for @forwardingWizardLocalPorts.
  ///
  /// In en, this message translates to:
  /// **'The destination is reached from the SSH host. The listen port is on this device.'**
  String get forwardingWizardLocalPorts;

  /// No description provided for @forwardingWizardRemotePorts.
  ///
  /// In en, this message translates to:
  /// **'The destination is reached from this device. The listen port is on the SSH host.'**
  String get forwardingWizardRemotePorts;

  /// No description provided for @forwardingWizardNameError.
  ///
  /// In en, this message translates to:
  /// **'Enter a label of 1–100 characters without control characters.'**
  String get forwardingWizardNameError;

  /// No description provided for @forwardingWizardListenError.
  ///
  /// In en, this message translates to:
  /// **'Enter 0–65535; 0 assigns a port automatically.'**
  String get forwardingWizardListenError;

  /// No description provided for @forwardingWizardTargetError.
  ///
  /// In en, this message translates to:
  /// **'Enter a destination hostname or IP without whitespace.'**
  String get forwardingWizardTargetError;

  /// No description provided for @forwardingWizardPortError.
  ///
  /// In en, this message translates to:
  /// **'Enter a destination port from 1–65535.'**
  String get forwardingWizardPortError;

  /// No description provided for @forwardingRuleEdit.
  ///
  /// In en, this message translates to:
  /// **'Forwarding details'**
  String get forwardingRuleEdit;

  /// No description provided for @forwardingRuleName.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get forwardingRuleName;

  /// No description provided for @forwardingRuleHost.
  ///
  /// In en, this message translates to:
  /// **'SSH host'**
  String get forwardingRuleHost;

  /// No description provided for @forwardingRuleSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved rules'**
  String get forwardingRuleSaved;

  /// No description provided for @forwardingRuleEmpty.
  ///
  /// In en, this message translates to:
  /// **'Set up port forwarding'**
  String get forwardingRuleEmpty;

  /// No description provided for @forwardingRuleNote.
  ///
  /// In en, this message translates to:
  /// **'Save access to databases, web apps and other services. Rules stay encrypted on this device and only start when you choose Start.'**
  String get forwardingRuleNote;

  /// No description provided for @forwardingRuleInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a label, a listen port from 0–65535 and a valid destination (port 1–65535).'**
  String get forwardingRuleInvalid;

  /// No description provided for @forwardingRuleHostMissing.
  ///
  /// In en, this message translates to:
  /// **'Select a saved SSH host. The previous host may have been removed or changed.'**
  String get forwardingRuleHostMissing;

  /// No description provided for @forwardingRuleChanged.
  ///
  /// In en, this message translates to:
  /// **'The saved rule changed. Select it again before starting.'**
  String get forwardingRuleChanged;

  /// No description provided for @forwardingRuleStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get forwardingRuleStart;

  /// No description provided for @forwardingRuleStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get forwardingRuleStop;

  /// No description provided for @forwardingRuleStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get forwardingRuleStopped;

  /// No description provided for @forwardingRuleRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get forwardingRuleRunning;

  /// No description provided for @forwardingRuleBusy.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get forwardingRuleBusy;

  /// No description provided for @forwardingRuleStopToEdit.
  ///
  /// In en, this message translates to:
  /// **'Stop this rule before editing or deleting it. Closing the SSH tab also stops its tunnels.'**
  String get forwardingRuleStopToEdit;

  /// No description provided for @forwardingRuleLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get forwardingRuleLocal;

  /// No description provided for @forwardingRuleRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get forwardingRuleRemote;

  /// No description provided for @forwardingRuleDynamic.
  ///
  /// In en, this message translates to:
  /// **'Dynamic'**
  String get forwardingRuleDynamic;

  /// No description provided for @forwardingRuleLocalNote.
  ///
  /// In en, this message translates to:
  /// **'This device → SSH host → destination. Listen address: 127.0.0.1 on this device.'**
  String get forwardingRuleLocalNote;

  /// No description provided for @forwardingRuleRemoteNote.
  ///
  /// In en, this message translates to:
  /// **'SSH host → this device → destination. Listen address: 127.0.0.1 on the SSH host.'**
  String get forwardingRuleRemoteNote;

  /// No description provided for @forwardingRuleDynamicNote.
  ///
  /// In en, this message translates to:
  /// **'SOCKS5 proxy on this device → SSH host. Listen address: 127.0.0.1; no fixed destination.'**
  String get forwardingRuleDynamicNote;

  /// No description provided for @forwardingRuleDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved rule changes?'**
  String get forwardingRuleDiscard;

  /// No description provided for @forwardingRuleDiscardNote.
  ///
  /// In en, this message translates to:
  /// **'Saved rules and running tunnels will not be changed.'**
  String get forwardingRuleDiscardNote;

  /// No description provided for @forwardingRuleDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete rule'**
  String get forwardingRuleDelete;

  /// No description provided for @forwardingRuleDeleteNote.
  ///
  /// In en, this message translates to:
  /// **'Remove this saved configuration from this device?'**
  String get forwardingRuleDeleteNote;

  /// No description provided for @workspaceClearHostSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear host search'**
  String get workspaceClearHostSearch;

  /// No description provided for @workspaceAllGroups.
  ///
  /// In en, this message translates to:
  /// **'All groups'**
  String get workspaceAllGroups;

  /// No description provided for @workspaceSavedHostCount.
  ///
  /// In en, this message translates to:
  /// **'{count} saved'**
  String workspaceSavedHostCount(int count);

  /// No description provided for @workspaceFilteredHostCount.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total}'**
  String workspaceFilteredHostCount(int count, int total);

  /// No description provided for @workspaceHostCardSemantic.
  ///
  /// In en, this message translates to:
  /// **'{protocol}, {username} at {address}:{port}'**
  String workspaceHostCardSemantic(
    String protocol,
    String username,
    String address,
    int port,
  );

  /// No description provided for @workspaceSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get workspaceSelected;

  /// No description provided for @workspaceHostOpenHint.
  ///
  /// In en, this message translates to:
  /// **'Double-click or press Enter to connect'**
  String get workspaceHostOpenHint;

  /// No description provided for @workspaceHostDetails.
  ///
  /// In en, this message translates to:
  /// **'Host details'**
  String get workspaceHostDetails;

  /// No description provided for @workspaceBackToHosts.
  ///
  /// In en, this message translates to:
  /// **'Back to hosts'**
  String get workspaceBackToHosts;

  /// No description provided for @workspaceEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get workspaceEdit;

  /// No description provided for @workspaceConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get workspaceConnect;

  /// No description provided for @workspaceDetailEmpty.
  ///
  /// In en, this message translates to:
  /// **'Select a host to see details.'**
  String get workspaceDetailEmpty;

  /// No description provided for @workspaceDetailEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a host to open details.'**
  String get workspaceDetailEmptyHint;

  /// No description provided for @workspaceCredentialNone.
  ///
  /// In en, this message translates to:
  /// **'No saved credential'**
  String get workspaceCredentialNone;

  /// No description provided for @workspaceCredentialSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved and hidden'**
  String get workspaceCredentialSaved;

  /// No description provided for @workspaceCredential.
  ///
  /// In en, this message translates to:
  /// **'Credential'**
  String get workspaceCredential;

  /// No description provided for @workspaceAuthMethod.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get workspaceAuthMethod;

  /// No description provided for @workspaceAuthTelnet.
  ///
  /// In en, this message translates to:
  /// **'Telnet'**
  String get workspaceAuthTelnet;

  /// No description provided for @workspaceAuthAgent.
  ///
  /// In en, this message translates to:
  /// **'ssh-agent'**
  String get workspaceAuthAgent;

  /// No description provided for @workspaceAuthKey.
  ///
  /// In en, this message translates to:
  /// **'Private key'**
  String get workspaceAuthKey;

  /// No description provided for @workspaceAuthPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get workspaceAuthPassword;

  /// No description provided for @workspaceAuthNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get workspaceAuthNone;

  /// No description provided for @workspaceFieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get workspaceFieldName;

  /// No description provided for @workspaceFieldProtocol.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get workspaceFieldProtocol;

  /// No description provided for @workspaceFieldAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get workspaceFieldAddress;

  /// No description provided for @workspaceFieldPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get workspaceFieldPort;

  /// No description provided for @workspaceFieldUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get workspaceFieldUsername;

  /// No description provided for @workspaceFieldGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get workspaceFieldGroup;

  /// No description provided for @hostGroupsNew.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get hostGroupsNew;

  /// No description provided for @hostGroupsEdit.
  ///
  /// In en, this message translates to:
  /// **'Rename or move group'**
  String get hostGroupsEdit;

  /// No description provided for @hostGroupsName.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get hostGroupsName;

  /// No description provided for @hostGroupsParent.
  ///
  /// In en, this message translates to:
  /// **'Parent group'**
  String get hostGroupsParent;

  /// No description provided for @hostGroupsRoot.
  ///
  /// In en, this message translates to:
  /// **'Top level'**
  String get hostGroupsRoot;

  /// No description provided for @hostGroupsEffect.
  ///
  /// In en, this message translates to:
  /// **'Subgroups and their hosts move together. Open sessions stay connected.'**
  String get hostGroupsEffect;

  /// No description provided for @hostGroupsInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a name without /, control characters, leading or trailing spaces, . or ..; choose a parent for nesting.'**
  String get hostGroupsInvalid;

  /// No description provided for @hostGroupsExists.
  ///
  /// In en, this message translates to:
  /// **'A group already exists at that path. Choose another name or parent.'**
  String get hostGroupsExists;

  /// No description provided for @hostGroupsCycle.
  ///
  /// In en, this message translates to:
  /// **'A group cannot move into itself or one of its subgroups.'**
  String get hostGroupsCycle;

  /// No description provided for @hostGroupsChanged.
  ///
  /// In en, this message translates to:
  /// **'The group changed. Reopen its management form and try again.'**
  String get hostGroupsChanged;

  /// No description provided for @hostGroupsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the group. Your input and previous groups are kept; try again.'**
  String get hostGroupsSaveFailed;

  /// No description provided for @hostGroupsEmpty.
  ///
  /// In en, this message translates to:
  /// **'This group has no hosts yet'**
  String get hostGroupsEmpty;

  /// No description provided for @hostGroupsHelper.
  ///
  /// In en, this message translates to:
  /// **'Use / for nested groups, e.g. Production/Web.'**
  String get hostGroupsHelper;

  /// No description provided for @hostGroupsBrowse.
  ///
  /// In en, this message translates to:
  /// **'Subgroups · counts include descendant hosts'**
  String get hostGroupsBrowse;

  /// No description provided for @workspaceHostTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get workspaceHostTags;

  /// No description provided for @hostTagsHelper.
  ///
  /// In en, this message translates to:
  /// **'Separate tags with commas. Select multiple tags to match all. Up to 20 tags, 40 characters each.'**
  String get hostTagsHelper;

  /// No description provided for @hostTagsInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use up to 20 tags, 40 characters each, without commas or control characters inside a tag.'**
  String get hostTagsInvalid;

  /// No description provided for @hostTagsChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose an existing tag'**
  String get hostTagsChoose;

  /// No description provided for @hostTagsNoExisting.
  ///
  /// In en, this message translates to:
  /// **'No existing tags'**
  String get hostTagsNoExisting;

  /// No description provided for @hostTagsFilterHint.
  ///
  /// In en, this message translates to:
  /// **'Match all selected tags'**
  String get hostTagsFilterHint;

  /// No description provided for @hostClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get hostClearFilters;

  /// No description provided for @workspaceSectionConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get workspaceSectionConnection;

  /// No description provided for @workspaceConnectionEditVault.
  ///
  /// In en, this message translates to:
  /// **'Edit in vault'**
  String get workspaceConnectionEditVault;

  /// No description provided for @workspaceSectionAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get workspaceSectionAuth;

  /// No description provided for @workspaceSectionStatus.
  ///
  /// In en, this message translates to:
  /// **'Server status'**
  String get workspaceSectionStatus;

  /// No description provided for @workspaceSectionJumps.
  ///
  /// In en, this message translates to:
  /// **'Jump hosts'**
  String get workspaceSectionJumps;

  /// No description provided for @workspaceProbeSetting.
  ///
  /// In en, this message translates to:
  /// **'Periodic status probe'**
  String get workspaceProbeSetting;

  /// No description provided for @workspaceProbeOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get workspaceProbeOn;

  /// No description provided for @workspaceProbeOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get workspaceProbeOff;

  /// No description provided for @workspaceJumpMissing.
  ///
  /// In en, this message translates to:
  /// **'Missing jump host'**
  String get workspaceJumpMissing;

  /// No description provided for @workspaceUngrouped.
  ///
  /// In en, this message translates to:
  /// **'Ungrouped'**
  String get workspaceUngrouped;

  /// No description provided for @workspaceOpenHostOverview.
  ///
  /// In en, this message translates to:
  /// **'Host list'**
  String get workspaceOpenHostOverview;

  /// No description provided for @workspaceNewLocalSession.
  ///
  /// In en, this message translates to:
  /// **'Local terminal'**
  String get workspaceNewLocalSession;

  /// No description provided for @workspaceRecentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{kind} · {time} · {count} connections'**
  String workspaceRecentSubtitle(String kind, String time, int count);

  /// No description provided for @workspaceTerminalOutputKept.
  ///
  /// In en, this message translates to:
  /// **'{status}. Terminal output is preserved.'**
  String workspaceTerminalOutputKept(String status);

  /// No description provided for @workspaceReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get workspaceReconnect;

  /// No description provided for @workspaceReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get workspaceReconnecting;

  /// No description provided for @workspaceFilesNeedSsh.
  ///
  /// In en, this message translates to:
  /// **'File transfer needs an SSH host.'**
  String get workspaceFilesNeedSsh;

  /// No description provided for @workspaceProtocolChangedReopen.
  ///
  /// In en, this message translates to:
  /// **'The host protocol changed. Reopen it from the host library.'**
  String get workspaceProtocolChangedReopen;

  /// No description provided for @workspaceProbeCpuUnknown.
  ///
  /// In en, this message translates to:
  /// **'CPU — · Memory —'**
  String get workspaceProbeCpuUnknown;

  /// No description provided for @workspaceProbeUptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime {value}'**
  String workspaceProbeUptime(String value);

  /// No description provided for @workspaceProbeSampling.
  ///
  /// In en, this message translates to:
  /// **'Sampling'**
  String get workspaceProbeSampling;

  /// No description provided for @workspaceLockNeedsUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock salp first'**
  String get workspaceLockNeedsUnlock;

  /// No description provided for @workspaceRecoveryCleaned.
  ///
  /// In en, this message translates to:
  /// **'The previous download was interrupted; cleaned {count} temporary files.'**
  String workspaceRecoveryCleaned(int count);

  /// No description provided for @workspaceRecoveryUncertain.
  ///
  /// In en, this message translates to:
  /// **'{count} files have an unknown completion state; check the destination.'**
  String workspaceRecoveryUncertain(int count);

  /// No description provided for @workspaceRecoveryPending.
  ///
  /// In en, this message translates to:
  /// **'{count} temporary files cannot be cleaned yet; restore destination access and reopen the app.'**
  String workspaceRecoveryPending(int count);

  /// No description provided for @workspaceDismiss.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get workspaceDismiss;

  /// No description provided for @workspaceProbePausedHidden.
  ///
  /// In en, this message translates to:
  /// **'App hidden; sampling paused'**
  String get workspaceProbePausedHidden;

  /// No description provided for @workspaceProbePausedLocked.
  ///
  /// In en, this message translates to:
  /// **'App locked; waiting for manual retry'**
  String get workspaceProbePausedLocked;

  /// No description provided for @workspaceMasterPasswordIncorrect.
  ///
  /// In en, this message translates to:
  /// **'Incorrect master password'**
  String get workspaceMasterPasswordIncorrect;

  /// No description provided for @workspaceRecentRecordFailed.
  ///
  /// In en, this message translates to:
  /// **'Connected, but the recent record could not be saved.'**
  String get workspaceRecentRecordFailed;

  /// No description provided for @workspaceVncConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to unencrypted VNC?'**
  String get workspaceVncConfirmTitle;

  /// No description provided for @workspaceVncConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Direct VNC video and keyboard input are unencrypted, and legacy password authentication is weak. Use it only on a trusted network or configure an SSH jump host.'**
  String get workspaceVncConfirmBody;

  /// No description provided for @workspaceRdpCertTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify RDP certificate'**
  String get workspaceRdpCertTitle;

  /// No description provided for @workspaceRdpCertBody.
  ///
  /// In en, this message translates to:
  /// **'The system cannot trust this certificate automatically. Verify the details below through a trusted channel; confirmation applies only to this connection.\n\n{details}'**
  String workspaceRdpCertBody(String details);

  /// No description provided for @workspaceHostActions.
  ///
  /// In en, this message translates to:
  /// **'Host actions'**
  String get workspaceHostActions;

  /// No description provided for @workspaceDeleteHostTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete host?'**
  String get workspaceDeleteHostTitle;

  /// No description provided for @workspaceDeleteHostBody.
  ///
  /// In en, this message translates to:
  /// **'{host}\nThis removes the host configuration and saved credentials, not remote data.'**
  String workspaceDeleteHostBody(String host);

  /// No description provided for @workspaceJumpHostInUse.
  ///
  /// In en, this message translates to:
  /// **'This host is still used as a jump host; update those paths first.'**
  String get workspaceJumpHostInUse;

  /// No description provided for @workspaceDeleteIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Delete did not finish; the existing configuration was preserved.'**
  String get workspaceDeleteIncomplete;

  /// No description provided for @workspaceConnectDesktop.
  ///
  /// In en, this message translates to:
  /// **'Connect desktop'**
  String get workspaceConnectDesktop;

  /// No description provided for @workspaceConnectTerminal.
  ///
  /// In en, this message translates to:
  /// **'Connect terminal'**
  String get workspaceConnectTerminal;

  /// No description provided for @workspaceOpenFileTransfer.
  ///
  /// In en, this message translates to:
  /// **'Open file transfer'**
  String get workspaceOpenFileTransfer;

  /// No description provided for @workspaceDuplicateConfig.
  ///
  /// In en, this message translates to:
  /// **'Duplicate configuration'**
  String get workspaceDuplicateConfig;

  /// No description provided for @workspaceHostHighlight.
  ///
  /// In en, this message translates to:
  /// **'Highlight rules for this host'**
  String get workspaceHostHighlight;

  /// No description provided for @workspaceDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get workspaceDelete;

  /// No description provided for @workspaceSplitLayout.
  ///
  /// In en, this message translates to:
  /// **'Split and layout'**
  String get workspaceSplitLayout;

  /// No description provided for @workspaceSplitApart.
  ///
  /// In en, this message translates to:
  /// **'Separate split'**
  String get workspaceSplitApart;

  /// No description provided for @workspaceSplitAxis.
  ///
  /// In en, this message translates to:
  /// **'Switch split direction'**
  String get workspaceSplitAxis;

  /// No description provided for @workspaceClosePane.
  ///
  /// In en, this message translates to:
  /// **'Close this pane'**
  String get workspaceClosePane;

  /// No description provided for @workspaceCloseCurrentPane.
  ///
  /// In en, this message translates to:
  /// **'Close current pane'**
  String get workspaceCloseCurrentPane;

  /// No description provided for @workspaceLocalHost.
  ///
  /// In en, this message translates to:
  /// **'This machine'**
  String get workspaceLocalHost;

  /// No description provided for @workspaceSshTunnel.
  ///
  /// In en, this message translates to:
  /// **'SSH tunnel'**
  String get workspaceSshTunnel;

  /// No description provided for @workspaceFindTerminalShortcut.
  ///
  /// In en, this message translates to:
  /// **'Find in terminal (Ctrl+Shift+F)'**
  String get workspaceFindTerminalShortcut;

  /// No description provided for @workspaceOpenSftpTab.
  ///
  /// In en, this message translates to:
  /// **'Open a separate SFTP tab'**
  String get workspaceOpenSftpTab;

  /// No description provided for @workspaceToggleSplit.
  ///
  /// In en, this message translates to:
  /// **'Toggle split'**
  String get workspaceToggleSplit;

  /// No description provided for @workspaceSessionTools.
  ///
  /// In en, this message translates to:
  /// **'Session tools'**
  String get workspaceSessionTools;

  /// No description provided for @workspaceSplit.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get workspaceSplit;

  /// No description provided for @workspaceCopySelectionShortcut.
  ///
  /// In en, this message translates to:
  /// **'Copy selection ({shortcut})'**
  String workspaceCopySelectionShortcut(String shortcut);

  /// No description provided for @workspacePasteShortcut.
  ///
  /// In en, this message translates to:
  /// **'Paste ({shortcut})'**
  String workspacePasteShortcut(String shortcut);

  /// No description provided for @workspaceSelectAllShortcut.
  ///
  /// In en, this message translates to:
  /// **'Select all output ({shortcut})'**
  String workspaceSelectAllShortcut(String shortcut);

  /// No description provided for @workspaceFindTerminal.
  ///
  /// In en, this message translates to:
  /// **'Find in terminal'**
  String get workspaceFindTerminal;

  /// No description provided for @workspaceCommandSnippets.
  ///
  /// In en, this message translates to:
  /// **'Command snippets'**
  String get workspaceCommandSnippets;

  /// No description provided for @workspaceStartEncryptedLog.
  ///
  /// In en, this message translates to:
  /// **'Start local encrypted log'**
  String get workspaceStartEncryptedLog;

  /// No description provided for @workspaceStopLogging.
  ///
  /// In en, this message translates to:
  /// **'Stop logging'**
  String get workspaceStopLogging;

  /// No description provided for @workspaceViewLocalLogs.
  ///
  /// In en, this message translates to:
  /// **'View local logs'**
  String get workspaceViewLocalLogs;

  /// No description provided for @workspaceLogRecordTitle.
  ///
  /// In en, this message translates to:
  /// **'Record this session\'s output?'**
  String get workspaceLogRecordTitle;

  /// No description provided for @workspaceLogRecordBody.
  ///
  /// In en, this message translates to:
  /// **'{policy} Change this in “View local logs → Log settings”.'**
  String workspaceLogRecordBody(String policy);

  /// No description provided for @workspaceLogCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the log'**
  String get workspaceLogCreateFailed;

  /// No description provided for @workspaceCloseBanner.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get workspaceCloseBanner;

  /// No description provided for @workspaceCloseSession.
  ///
  /// In en, this message translates to:
  /// **'Close session'**
  String get workspaceCloseSession;

  /// No description provided for @workspaceCloseSplitSession.
  ///
  /// In en, this message translates to:
  /// **'Close split session'**
  String get workspaceCloseSplitSession;

  /// No description provided for @workspaceSessionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Session unavailable'**
  String get workspaceSessionUnavailable;

  /// No description provided for @workspaceSystemLockTitle.
  ///
  /// In en, this message translates to:
  /// **'Waiting for system unlock'**
  String get workspaceSystemLockTitle;

  /// No description provided for @workspaceSystemLockBody.
  ///
  /// In en, this message translates to:
  /// **'Connections are preserved; waiting for the system session to resume (depends on the OS lock policy).'**
  String get workspaceSystemLockBody;

  /// No description provided for @workspaceLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'salp is locked'**
  String get workspaceLockedTitle;

  /// No description provided for @workspaceSystemAuthNoPassword.
  ///
  /// In en, this message translates to:
  /// **'No app master password is set. salp only observes system session lock/unlock events and waits for the system session to resume.'**
  String get workspaceSystemAuthNoPassword;

  /// No description provided for @workspaceSystemAuthEventsCannotVerify.
  ///
  /// In en, this message translates to:
  /// **'These events cannot verify that a credential challenge occurred. Without an app master password, this path depends on the system lock-screen security policy.'**
  String get workspaceSystemAuthEventsCannotVerify;

  /// No description provided for @workspaceSystemAuthRecommend.
  ///
  /// In en, this message translates to:
  /// **'Enable a system lock-screen credential (password, PIN, biometrics, etc.), then lock and unlock the system session.'**
  String get workspaceSystemAuthRecommend;

  /// No description provided for @workspaceSystemAuthAppVerification.
  ///
  /// In en, this message translates to:
  /// **'For app-level verification, set a master password before locking.'**
  String get workspaceSystemAuthAppVerification;

  /// No description provided for @workspaceSystemAuthConnectionsPreserved.
  ///
  /// In en, this message translates to:
  /// **'Connections are preserved; waiting for the system session to resume. OS lock/unlock events only indicate session state changes, not completed credential verification.'**
  String get workspaceSystemAuthConnectionsPreserved;

  /// No description provided for @workspaceLockKeepWorking.
  ///
  /// In en, this message translates to:
  /// **'Connections are preserved; unlock to continue working.'**
  String get workspaceLockKeepWorking;

  /// No description provided for @workspaceMasterPassword.
  ///
  /// In en, this message translates to:
  /// **'Master password'**
  String get workspaceMasterPassword;

  /// No description provided for @workspaceVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying…'**
  String get workspaceVerifying;

  /// No description provided for @workspaceUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get workspaceUnlock;

  /// No description provided for @workspaceUnlockFailed.
  ///
  /// In en, this message translates to:
  /// **'Incorrect master password or verification failed'**
  String get workspaceUnlockFailed;

  /// No description provided for @workspaceUnlockStale.
  ///
  /// In en, this message translates to:
  /// **'Unlock expired; the app remains locked'**
  String get workspaceUnlockStale;

  /// No description provided for @hostEditorHostKeyFirstTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm the host key for the first connection'**
  String get hostEditorHostKeyFirstTitle;

  /// No description provided for @hostEditorHostKeyChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'Host key changed'**
  String get hostEditorHostKeyChangedTitle;

  /// No description provided for @hostEditorHostKeyFirstBody.
  ///
  /// In en, this message translates to:
  /// **'Verify the fingerprint through a trusted channel. After saving, click connect again.'**
  String get hostEditorHostKeyFirstBody;

  /// No description provided for @hostEditorHostKeyChangedBody.
  ///
  /// In en, this message translates to:
  /// **'Connection blocked. Verify why the key changed; after saving the new key, reconnect.'**
  String get hostEditorHostKeyChangedBody;

  /// No description provided for @hostEditorHostKeyPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previously saved key'**
  String get hostEditorHostKeyPrevious;

  /// No description provided for @hostEditorCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get hostEditorCancel;

  /// No description provided for @hostEditorTrustAndSaveKey.
  ///
  /// In en, this message translates to:
  /// **'Trust and save this key'**
  String get hostEditorTrustAndSaveKey;

  /// No description provided for @hostEditorServerAuth.
  ///
  /// In en, this message translates to:
  /// **'Server authentication'**
  String get hostEditorServerAuth;

  /// No description provided for @hostEditorContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get hostEditorContinue;

  /// No description provided for @hostEditorConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get hostEditorConfirm;

  /// No description provided for @hostEditorOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get hostEditorOk;

  /// No description provided for @hostEditorCopyName.
  ///
  /// In en, this message translates to:
  /// **'Copy of {label}'**
  String hostEditorCopyName(String label);

  /// No description provided for @hostEditorCopyNameIndex.
  ///
  /// In en, this message translates to:
  /// **'Copy {index} of {label}'**
  String hostEditorCopyNameIndex(String label, int index);

  /// No description provided for @hostEditorAddressRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a host name or IP address'**
  String get hostEditorAddressRequired;

  /// No description provided for @hostEditorAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'The address must not contain a protocol, path, username or spaces'**
  String get hostEditorAddressInvalid;

  /// No description provided for @hostEditorPortInvalid.
  ///
  /// In en, this message translates to:
  /// **'The port must be an integer from 1 to 65535'**
  String get hostEditorPortInvalid;

  /// No description provided for @hostEditorUsernameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the login username'**
  String get hostEditorUsernameRequired;

  /// No description provided for @hostEditorJumpUnavailable.
  ///
  /// In en, this message translates to:
  /// **'An unavailable jump host is selected. Remove or reselect it before saving.'**
  String get hostEditorJumpUnavailable;

  /// No description provided for @hostEditorEditExpired.
  ///
  /// In en, this message translates to:
  /// **'This edit is no longer valid. Close the editor and open it again.'**
  String get hostEditorEditExpired;

  /// No description provided for @hostEditorSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed; check the system secure storage and disk space'**
  String get hostEditorSaveFailed;

  /// No description provided for @hostEditorDiscardNewTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved host?'**
  String get hostEditorDiscardNewTitle;

  /// No description provided for @hostEditorDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'Closing discards these changes; saved hosts are unaffected.'**
  String get hostEditorDiscardBody;

  /// No description provided for @hostEditorContinueEditing.
  ///
  /// In en, this message translates to:
  /// **'Continue editing'**
  String get hostEditorContinueEditing;

  /// No description provided for @hostEditorDiscardChanges.
  ///
  /// In en, this message translates to:
  /// **'Discard changes'**
  String get hostEditorDiscardChanges;

  /// No description provided for @hostEditorSaveNewTitle.
  ///
  /// In en, this message translates to:
  /// **'Save new host?'**
  String get hostEditorSaveNewTitle;

  /// No description provided for @hostEditorSaveChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Save unsaved changes?'**
  String get hostEditorSaveChangesTitle;

  /// No description provided for @hostEditorSaveChoiceBody.
  ///
  /// In en, this message translates to:
  /// **'Save these changes, discard them and continue, or return to editing.'**
  String get hostEditorSaveChoiceBody;

  /// No description provided for @hostEditorSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get hostEditorSave;

  /// No description provided for @hostEditorChooseGroup.
  ///
  /// In en, this message translates to:
  /// **'Choose an existing group'**
  String get hostEditorChooseGroup;

  /// No description provided for @hostEditorCopyTitle.
  ///
  /// In en, this message translates to:
  /// **'Duplicate host'**
  String get hostEditorCopyTitle;

  /// No description provided for @hostEditorCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'New host'**
  String get hostEditorCreateTitle;

  /// No description provided for @hostEditorEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit host'**
  String get hostEditorEditTitle;

  /// No description provided for @hostEditorCopyNote.
  ///
  /// In en, this message translates to:
  /// **'Reuses the connection and authentication data of “{host}”, saved as an independently editable copy.'**
  String hostEditorCopyNote(String host);

  /// No description provided for @hostEditorSectionJumps.
  ///
  /// In en, this message translates to:
  /// **'Jump hosts'**
  String get hostEditorSectionJumps;

  /// No description provided for @hostEditorProbeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off by default; pauses after a failed sample and waits for manual retry.'**
  String get hostEditorProbeSubtitle;

  /// No description provided for @hostEditorProbeInterval.
  ///
  /// In en, this message translates to:
  /// **'Probe interval'**
  String get hostEditorProbeInterval;

  /// No description provided for @hostEditorSeconds.
  ///
  /// In en, this message translates to:
  /// **'{value} s'**
  String hostEditorSeconds(int value);

  /// No description provided for @hostEditorMinutes.
  ///
  /// In en, this message translates to:
  /// **'{value} min'**
  String hostEditorMinutes(int value);

  /// No description provided for @hostEditorProbePersistent.
  ///
  /// In en, this message translates to:
  /// **'Keeps a separate SSH connection; after an unexpected disconnect, retry manually.'**
  String get hostEditorProbePersistent;

  /// No description provided for @hostEditorProbeRelease.
  ///
  /// In en, this message translates to:
  /// **'Releases the temporary SSH connection after each sample and reconnects next cycle.'**
  String get hostEditorProbeRelease;

  /// No description provided for @hostEditorUseAgent.
  ///
  /// In en, this message translates to:
  /// **'Use this machine\'s ssh-agent'**
  String get hostEditorUseAgent;

  /// No description provided for @hostEditorUseAgentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign locally with already loaded keys'**
  String get hostEditorUseAgentSubtitle;

  /// No description provided for @hostEditorPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get hostEditorPassword;

  /// No description provided for @hostEditorNoKey.
  ///
  /// In en, this message translates to:
  /// **'No private key selected'**
  String get hostEditorNoKey;

  /// No description provided for @hostEditorKeyLoaded.
  ///
  /// In en, this message translates to:
  /// **'Private key loaded (encrypted at rest)'**
  String get hostEditorKeyLoaded;

  /// No description provided for @hostEditorKeyReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Private key read failed, exceeded 1 MiB, or the authorization expired'**
  String get hostEditorKeyReadFailed;

  /// No description provided for @hostEditorChooseKey.
  ///
  /// In en, this message translates to:
  /// **'Choose private key'**
  String get hostEditorChooseKey;

  /// No description provided for @hostEditorRemoveKey.
  ///
  /// In en, this message translates to:
  /// **'Remove private key'**
  String get hostEditorRemoveKey;

  /// No description provided for @hostEditorPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Private key passphrase'**
  String get hostEditorPassphrase;

  /// No description provided for @hostEditorProtocolPasswordOnly.
  ///
  /// In en, this message translates to:
  /// **'{protocol} uses password authentication only; SSH keys and the local ssh-agent are not used.'**
  String hostEditorProtocolPasswordOnly(String protocol);

  /// No description provided for @hostEditorTelnetNote.
  ///
  /// In en, this message translates to:
  /// **'Telnet has no built-in authentication; enter login credentials in the terminal after connecting.'**
  String get hostEditorTelnetNote;

  /// No description provided for @hostEditorJumpHint.
  ///
  /// In en, this message translates to:
  /// **'Builds the SSH path in add order, up to 8 hosts.'**
  String get hostEditorJumpHint;

  /// No description provided for @hostEditorJumpMissingRow.
  ///
  /// In en, this message translates to:
  /// **'Jump host no longer exists'**
  String get hostEditorJumpMissingRow;

  /// No description provided for @hostEditorChooseJump.
  ///
  /// In en, this message translates to:
  /// **'Choose SSH or Mosh host'**
  String get hostEditorChooseJump;

  /// No description provided for @hostEditorRemoveJump.
  ///
  /// In en, this message translates to:
  /// **'Remove jump host {index}'**
  String hostEditorRemoveJump(int index);

  /// No description provided for @hostEditorAddJump.
  ///
  /// In en, this message translates to:
  /// **'Add jump host'**
  String get hostEditorAddJump;

  /// No description provided for @hostEditorSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get hostEditorSaving;

  /// No description provided for @hostEditorSaveHost.
  ///
  /// In en, this message translates to:
  /// **'Save host'**
  String get hostEditorSaveHost;

  /// No description provided for @hostEditorSaveAndConnect.
  ///
  /// In en, this message translates to:
  /// **'Save and connect'**
  String get hostEditorSaveAndConnect;

  /// No description provided for @hostEditorUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Unsaved'**
  String get hostEditorUnsaved;

  /// No description provided for @auxImportNyaPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock NyaTerm backup'**
  String get auxImportNyaPasswordTitle;

  /// No description provided for @auxImportNyaPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Backup password'**
  String get auxImportNyaPasswordLabel;

  /// No description provided for @auxImportNyaPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the backup password'**
  String get auxImportNyaPasswordRequired;

  /// No description provided for @auxImportNyaPasswordRetry.
  ///
  /// In en, this message translates to:
  /// **'The password is incorrect or this backup cannot be opened. Try again.'**
  String get auxImportNyaPasswordRetry;

  /// No description provided for @auxImportNyaUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This NyaTerm backup uses an unsupported format, version, or encryption parameter; nothing was imported'**
  String get auxImportNyaUnsupported;

  /// No description provided for @auxImportNyaCorrupt.
  ///
  /// In en, this message translates to:
  /// **'This NyaTerm backup is truncated or corrupt; nothing was imported'**
  String get auxImportNyaCorrupt;

  /// No description provided for @auxImportNyaTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This NyaTerm backup exceeds the supported size limit'**
  String get auxImportNyaTooLarge;

  /// No description provided for @auxImportNyaCredentialsReady.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No credentials to import} one{1 credential will be imported} other{{count} credentials will be imported}}'**
  String auxImportNyaCredentialsReady(int count);

  /// No description provided for @auxImportNyaCredentialNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Import saved credentials?'**
  String get auxImportNyaCredentialNoticeTitle;

  /// No description provided for @auxImportNyaCredentialNotice.
  ///
  /// In en, this message translates to:
  /// **'This backup contains credentials that will be stored in the Salp vault for the new hosts. If cloud sync is enabled, they may be included in syncEntries(). Existing hosts and credentials are not overwritten. Continue?'**
  String get auxImportNyaCredentialNotice;

  /// No description provided for @auxImportNyaCredentialConfirm.
  ///
  /// In en, this message translates to:
  /// **'Import credentials'**
  String get auxImportNyaCredentialConfirm;

  /// No description provided for @auxImportNyaPreviewStale.
  ///
  /// In en, this message translates to:
  /// **'Existing hosts changed after the preview; nothing was imported. Preview again.'**
  String get auxImportNyaPreviewStale;

  /// No description provided for @storageImportNyaSessionsInvalid.
  ///
  /// In en, this message translates to:
  /// **'NyaTerm snapshot sessions are missing or invalid; nothing was imported'**
  String get storageImportNyaSessionsInvalid;

  /// No description provided for @storageImportNyaSnapshotCorrupt.
  ///
  /// In en, this message translates to:
  /// **'NyaTerm snapshot data is malformed; nothing was imported'**
  String get storageImportNyaSnapshotCorrupt;

  /// No description provided for @storageImportNyaHostConflict.
  ///
  /// In en, this message translates to:
  /// **'{context}: a host with the same ID or address already exists; the host and its credential were skipped'**
  String storageImportNyaHostConflict(String context);

  /// No description provided for @storageImportNyaDuplicateConnection.
  ///
  /// In en, this message translates to:
  /// **'{context}: duplicate NyaTerm connection ID; the host was skipped'**
  String storageImportNyaDuplicateConnection(String context);

  /// No description provided for @storageImportNyaProxySkipped.
  ///
  /// In en, this message translates to:
  /// **'{context}: the connection uses a proxy profile; the host was skipped — configure the proxy manually'**
  String storageImportNyaProxySkipped(String context);

  /// No description provided for @storageImportNyaHostKeyAliasSkipped.
  ///
  /// In en, this message translates to:
  /// **'{context}: the connection uses an SSH host-key alias that cannot be represented; the host was skipped'**
  String storageImportNyaHostKeyAliasSkipped(String context);

  /// No description provided for @storageImportNyaNetworkUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{context}: unsupported NyaTerm network settings; the host was skipped'**
  String storageImportNyaNetworkUnsupported(String context);

  /// No description provided for @storageImportNyaJumpUnresolved.
  ///
  /// In en, this message translates to:
  /// **'{context}: the jump host is missing, is not SSH, or was skipped; the host was skipped'**
  String storageImportNyaJumpUnresolved(String context);

  /// No description provided for @storageImportNyaJumpCycle.
  ///
  /// In en, this message translates to:
  /// **'{context}: jump hosts form a cycle; the host was skipped'**
  String storageImportNyaJumpCycle(String context);

  /// No description provided for @storageImportNyaJumpInvalid.
  ///
  /// In en, this message translates to:
  /// **'{context}: jump path is duplicated or too long; the host was skipped'**
  String storageImportNyaJumpInvalid(String context);

  /// No description provided for @storageImportNyaGroupUnresolved.
  ///
  /// In en, this message translates to:
  /// **'{context}: the NyaTerm group was not found; the host is imported without a group'**
  String storageImportNyaGroupUnresolved(String context);

  /// No description provided for @storageImportNyaGroupInvalid.
  ///
  /// In en, this message translates to:
  /// **'{count} NyaTerm group relationships were invalid; affected hosts use the root group'**
  String storageImportNyaGroupInvalid(int count);

  /// No description provided for @storageImportNyaGroupNameSanitized.
  ///
  /// In en, this message translates to:
  /// **'{count} NyaTerm group names contained a path separator and were normalized'**
  String storageImportNyaGroupNameSanitized(int count);

  /// No description provided for @storageImportNyaAccountMissing.
  ///
  /// In en, this message translates to:
  /// **'{context}: the referenced saved account was not found; no credential was imported'**
  String storageImportNyaAccountMissing(String context);

  /// No description provided for @storageImportNyaAccountPasswordMissing.
  ///
  /// In en, this message translates to:
  /// **'{context}: the saved account password is empty or could not be decrypted; no password was imported'**
  String storageImportNyaAccountPasswordMissing(String context);

  /// No description provided for @storageImportNyaKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'{context}: the referenced SSH key was not found; no private key was imported'**
  String storageImportNyaKeyMissing(String context);

  /// No description provided for @storageImportNyaKeyDataMissing.
  ///
  /// In en, this message translates to:
  /// **'{context}: the referenced SSH key has no private key data; no private key was imported'**
  String storageImportNyaKeyDataMissing(String context);

  /// No description provided for @storageImportNyaPasswordLocked.
  ///
  /// In en, this message translates to:
  /// **'{context}: the inline password is locked or unreadable; no password was imported'**
  String storageImportNyaPasswordLocked(String context);

  /// No description provided for @storageImportNyaPasswordUnavailable.
  ///
  /// In en, this message translates to:
  /// **'{context}: no usable password was found for the selected authentication source'**
  String storageImportNyaPasswordUnavailable(String context);

  /// No description provided for @storageImportNyaPasswordSourceUnknown.
  ///
  /// In en, this message translates to:
  /// **'{context}: unknown password source; no password was imported'**
  String storageImportNyaPasswordSourceUnknown(String context);

  /// No description provided for @storageImportNyaUsernameSourceUnknown.
  ///
  /// In en, this message translates to:
  /// **'{context}: unknown username source; the connection username was used'**
  String storageImportNyaUsernameSourceUnknown(String context);

  /// No description provided for @storageImportNyaKeyRefIgnored.
  ///
  /// In en, this message translates to:
  /// **'{context}: a key reference is present but the authentication mode is not key; the key was not imported'**
  String storageImportNyaKeyRefIgnored(String context);

  /// No description provided for @storageImportNyaOtpSkipped.
  ///
  /// In en, this message translates to:
  /// **'{context}: OTP authentication is not imported; configure it manually'**
  String storageImportNyaOtpSkipped(String context);

  /// No description provided for @storageImportNyaOtpEntriesSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count} OTP entries in the backup were not imported'**
  String storageImportNyaOtpEntriesSkipped(int count);

  /// No description provided for @storageImportNyaCertificateSkipped.
  ///
  /// In en, this message translates to:
  /// **'{context}: the SSH certificate is not imported and was not written as a private key'**
  String storageImportNyaCertificateSkipped(String context);

  /// No description provided for @storageImportNyaAgentSkipped.
  ///
  /// In en, this message translates to:
  /// **'{context}: SSH agent authentication is not imported; configure authentication manually'**
  String storageImportNyaAgentSkipped(String context);

  /// No description provided for @storageImportNyaAuthModeUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{context}: NyaTerm authentication mode {mode} is not supported; the host was imported without credentials'**
  String storageImportNyaAuthModeUnsupported(String context, String mode);

  /// No description provided for @storageImportNyaAuthFieldsUnknown.
  ///
  /// In en, this message translates to:
  /// **'{context}: unknown authentication fields were not imported: {fields}'**
  String storageImportNyaAuthFieldsUnknown(String context, String fields);

  /// No description provided for @storageImportNyaMasterKeyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Stored NyaTerm credentials could not be decrypted with this backup; hosts were imported without credentials'**
  String get storageImportNyaMasterKeyUnavailable;

  /// No description provided for @storageImportNyaSecretDecryptFailed.
  ///
  /// In en, this message translates to:
  /// **'Some NyaTerm credential fields could not be decrypted; they were not imported'**
  String get storageImportNyaSecretDecryptFailed;

  /// No description provided for @storageImportNyaExtraAccountsSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count} saved NyaTerm accounts are not linked to imported hosts and were not imported'**
  String storageImportNyaExtraAccountsSkipped(int count);

  /// No description provided for @storageImportNyaExtraKeysSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count} saved NyaTerm SSH keys are not linked to imported hosts and were not imported'**
  String storageImportNyaExtraKeysSkipped(int count);

  /// No description provided for @storageImportNyaSavedCredentialsSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count} NyaTerm terminal auto-fill credentials are not linked to a host and were not imported'**
  String storageImportNyaSavedCredentialsSkipped(int count);

  /// No description provided for @storageImportNyaProxiesSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count} proxy profiles in the backup were not imported'**
  String storageImportNyaProxiesSkipped(int count);

  /// No description provided for @storageImportNyaEntitiesSkipped.
  ///
  /// In en, this message translates to:
  /// **'NyaTerm data not imported: {entities}'**
  String storageImportNyaEntitiesSkipped(String entities);

  /// No description provided for @storageImportNyaRecordsInvalid.
  ///
  /// In en, this message translates to:
  /// **'{count} NyaTerm credential records had an invalid format and were not imported'**
  String storageImportNyaRecordsInvalid(int count);

  /// No description provided for @storageImportNyaDuplicateRecords.
  ///
  /// In en, this message translates to:
  /// **'{count} NyaTerm credential records had duplicate IDs; the first entry was used'**
  String storageImportNyaDuplicateRecords(int count);

  /// No description provided for @fleetDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get fleetDashboard;

  /// No description provided for @fleetOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get fleetOnline;

  /// No description provided for @fleetIdle.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get fleetIdle;

  /// No description provided for @fleetPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get fleetPaused;

  /// No description provided for @fleetTree.
  ///
  /// In en, this message translates to:
  /// **'Host tree'**
  String get fleetTree;

  /// No description provided for @fleetDisplay.
  ///
  /// In en, this message translates to:
  /// **'Wall display'**
  String get fleetDisplay;

  /// No description provided for @fleetLayout.
  ///
  /// In en, this message translates to:
  /// **'Workspace layout'**
  String get fleetLayout;

  /// No description provided for @fleetClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get fleetClassic;

  /// No description provided for @fleetFocus.
  ///
  /// In en, this message translates to:
  /// **'Terminal first'**
  String get fleetFocus;

  /// No description provided for @fleetMinimal.
  ///
  /// In en, this message translates to:
  /// **'Minimal'**
  String get fleetMinimal;

  /// No description provided for @fleetHost.
  ///
  /// In en, this message translates to:
  /// **'Host first'**
  String get fleetHost;

  /// No description provided for @fleetOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get fleetOverview;

  /// No description provided for @fleetSessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get fleetSessions;

  /// No description provided for @fleetNoSamples.
  ///
  /// In en, this message translates to:
  /// **'No current sample'**
  String get fleetNoSamples;

  /// No description provided for @fleetActivity.
  ///
  /// In en, this message translates to:
  /// **'Last connected'**
  String get fleetActivity;

  /// No description provided for @fleetMetrics.
  ///
  /// In en, this message translates to:
  /// **'Monitoring'**
  String get fleetMetrics;

  /// No description provided for @fleetReset.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get fleetReset;

  /// No description provided for @fleetSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save layout'**
  String get fleetSaveError;

  /// No description provided for @fleetTools.
  ///
  /// In en, this message translates to:
  /// **'Host tools'**
  String get fleetTools;

  /// No description provided for @fleetNext.
  ///
  /// In en, this message translates to:
  /// **'Next group'**
  String get fleetNext;

  /// No description provided for @fleetPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous group'**
  String get fleetPrevious;

  /// No description provided for @scriptFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder (use / for subfolders)'**
  String get scriptFolder;

  /// No description provided for @scriptNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get scriptNotes;

  /// No description provided for @scriptAllFolders.
  ///
  /// In en, this message translates to:
  /// **'All folders'**
  String get scriptAllFolders;

  /// No description provided for @scriptUnfiled.
  ///
  /// In en, this message translates to:
  /// **'Unfiled'**
  String get scriptUnfiled;

  /// No description provided for @scriptImport.
  ///
  /// In en, this message translates to:
  /// **'Import JSON'**
  String get scriptImport;

  /// No description provided for @scriptExport.
  ///
  /// In en, this message translates to:
  /// **'Export JSON'**
  String get scriptExport;

  /// No description provided for @scriptImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Import failed. Check JSON, field limits and vault availability. Nothing was imported.'**
  String get scriptImportInvalid;

  /// No description provided for @scriptImported.
  ///
  /// In en, this message translates to:
  /// **'Scripts imported'**
  String get scriptImported;

  /// No description provided for @scriptParametersRequired.
  ///
  /// In en, this message translates to:
  /// **'Fill every parameter before pasting.'**
  String get scriptParametersRequired;

  /// No description provided for @scriptParametersHint.
  ///
  /// In en, this message translates to:
  /// **'Define parameters by surrounding a name with two opening and two closing braces. Values are inserted literally; add shell quoting in the script when needed. Values are not saved.'**
  String get scriptParametersHint;

  /// No description provided for @scriptPreview.
  ///
  /// In en, this message translates to:
  /// **'Paste preview'**
  String get scriptPreview;

  /// No description provided for @scriptTransferNote.
  ///
  /// In en, this message translates to:
  /// **'Local JSON includes script text, folders and notes in plain text. Copy the export to a local file, or paste it here to import. Existing names are never overwritten.'**
  String get scriptTransferNote;

  /// No description provided for @scriptDetailsInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use a folder path up to 256 characters, without empty, dot or parent segments. Notes allow up to 8192 characters.'**
  String get scriptDetailsInvalid;

  /// No description provided for @auxServerHistory.
  ///
  /// In en, this message translates to:
  /// **'CPU history · last 5 min'**
  String get auxServerHistory;

  /// No description provided for @auxServerDisk.
  ///
  /// In en, this message translates to:
  /// **'Disk'**
  String get auxServerDisk;

  /// No description provided for @auxServerIo.
  ///
  /// In en, this message translates to:
  /// **'Disk I/O'**
  String get auxServerIo;

  /// No description provided for @auxServerTemperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get auxServerTemperature;

  /// No description provided for @auxServerAlerts.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get auxServerAlerts;

  /// No description provided for @auxServerAlertTriggered.
  ///
  /// In en, this message translates to:
  /// **'A server metric crossed its threshold'**
  String get auxServerAlertTriggered;

  /// No description provided for @auxServerAlertClear.
  ///
  /// In en, this message translates to:
  /// **'All metrics are below thresholds'**
  String get auxServerAlertClear;

  /// No description provided for @auxServerAlertThresholds.
  ///
  /// In en, this message translates to:
  /// **'Alert thresholds'**
  String get auxServerAlertThresholds;

  /// No description provided for @auxServerAlertHistory.
  ///
  /// In en, this message translates to:
  /// **'Recent alerts'**
  String get auxServerAlertHistory;

  /// No description provided for @auxServerCpuThreshold.
  ///
  /// In en, this message translates to:
  /// **'CPU'**
  String get auxServerCpuThreshold;

  /// No description provided for @auxServerMemoryThreshold.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get auxServerMemoryThreshold;

  /// No description provided for @auxServerTemperatureThreshold.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get auxServerTemperatureThreshold;

  /// No description provided for @auxServerNotify.
  ///
  /// In en, this message translates to:
  /// **'Notify me'**
  String get auxServerNotify;

  /// No description provided for @workspaceAddPane.
  ///
  /// In en, this message translates to:
  /// **'Add split pane'**
  String get workspaceAddPane;

  /// No description provided for @workspaceZoomPane.
  ///
  /// In en, this message translates to:
  /// **'Zoom pane'**
  String get workspaceZoomPane;

  /// No description provided for @workspaceRestorePanes.
  ///
  /// In en, this message translates to:
  /// **'Restore panes'**
  String get workspaceRestorePanes;

  /// No description provided for @workspaceLayouts.
  ///
  /// In en, this message translates to:
  /// **'Workspace layouts'**
  String get workspaceLayouts;

  /// No description provided for @workspaceSaveLayout.
  ///
  /// In en, this message translates to:
  /// **'Save current layouts'**
  String get workspaceSaveLayout;

  /// No description provided for @workspaceRestoreLayout.
  ///
  /// In en, this message translates to:
  /// **'Restore saved layouts'**
  String get workspaceRestoreLayout;

  /// No description provided for @workspaceLayoutDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Restored layout · disconnected'**
  String get workspaceLayoutDisconnected;

  /// No description provided for @workspaceLayoutFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to save or restore workspace layouts'**
  String get workspaceLayoutFailed;

  /// No description provided for @containerTitle.
  ///
  /// In en, this message translates to:
  /// **'Containers'**
  String get containerTitle;

  /// No description provided for @containerOwnership.
  ///
  /// In en, this message translates to:
  /// **'Uses remote account permissions. When set, io.salp.owner must match the remote UID.'**
  String get containerOwnership;

  /// No description provided for @containerLogs.
  ///
  /// In en, this message translates to:
  /// **'Logs (last 100 lines)'**
  String get containerLogs;

  /// No description provided for @containerDetails.
  ///
  /// In en, this message translates to:
  /// **'Logs / statistics'**
  String get containerDetails;

  /// No description provided for @containerRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get containerRefresh;

  /// No description provided for @containerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No containers in this runtime.'**
  String get containerEmpty;

  /// No description provided for @containerStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get containerStart;

  /// No description provided for @containerStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get containerStop;

  /// No description provided for @containerRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get containerRestart;

  /// No description provided for @containerCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get containerCancel;

  /// No description provided for @containerConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get containerConfirm;

  /// No description provided for @containerConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'{action} container {name}?'**
  String containerConfirmAction(String action, String name);

  /// No description provided for @containerCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Container command failed: {detail}'**
  String containerCommandFailed(String detail);

  /// No description provided for @containerMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get containerMemory;

  /// No description provided for @containerNoSamples.
  ///
  /// In en, this message translates to:
  /// **'Refresh details to collect statistics.'**
  String get containerNoSamples;

  /// No description provided for @containerNoLogs.
  ///
  /// In en, this message translates to:
  /// **'No log output.'**
  String get containerNoLogs;

  /// No description provided for @containerSamples.
  ///
  /// In en, this message translates to:
  /// **'Recent samples (up to 30)'**
  String get containerSamples;

  /// No description provided for @filesEditorOpen.
  ///
  /// In en, this message translates to:
  /// **'Edit / preview'**
  String get filesEditorOpen;

  /// No description provided for @filesEditorSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get filesEditorSave;

  /// No description provided for @filesEditorSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to remote'**
  String get filesEditorSaved;

  /// No description provided for @filesEditorReady.
  ///
  /// In en, this message translates to:
  /// **'UTF-8 · Ctrl/⌘+S to save'**
  String get filesEditorReady;

  /// No description provided for @filesEditorPreview.
  ///
  /// In en, this message translates to:
  /// **'Read-only preview'**
  String get filesEditorPreview;

  /// No description provided for @filesEditorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Empty file'**
  String get filesEditorEmpty;

  /// No description provided for @filesEditorUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get filesEditorUnsaved;

  /// No description provided for @filesEditorDiscardPrompt.
  ///
  /// In en, this message translates to:
  /// **'Discard your changes and close this file?'**
  String get filesEditorDiscardPrompt;

  /// No description provided for @filesEditorDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard changes'**
  String get filesEditorDiscard;

  /// No description provided for @filesEditorConflict.
  ///
  /// In en, this message translates to:
  /// **'The remote file changed. Your edits are kept. Reload discards your edits; overwrite replaces the detected remote version.'**
  String get filesEditorConflict;

  /// No description provided for @filesEditorReload.
  ///
  /// In en, this message translates to:
  /// **'Reload remote'**
  String get filesEditorReload;

  /// No description provided for @filesEditorOverwrite.
  ///
  /// In en, this message translates to:
  /// **'Overwrite remote'**
  String get filesEditorOverwrite;

  /// No description provided for @filesEditorSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed. Your edits are kept. Check the connection, permissions, size limit and server atomic rename support before retrying.'**
  String get filesEditorSaveFailed;

  /// No description provided for @filesEditorReloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not reload a UTF-8 text file. Your edits are kept.'**
  String get filesEditorReloadFailed;

  /// No description provided for @filesEditorUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This is not a supported UTF-8 text or image file. Download it to open externally.'**
  String get filesEditorUnsupported;

  /// No description provided for @filesEditorImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to decode this image.'**
  String get filesEditorImageFailed;

  /// No description provided for @filesEditorRegularOnly.
  ///
  /// In en, this message translates to:
  /// **'Only regular files can be edited or previewed. Symbolic links are not followed.'**
  String get filesEditorRegularOnly;

  /// No description provided for @filesEditorReadChanged.
  ///
  /// In en, this message translates to:
  /// **'The remote file changed while being read. Open it again.'**
  String get filesEditorReadChanged;

  /// No description provided for @themePresetDracula.
  ///
  /// In en, this message translates to:
  /// **'Dracula'**
  String get themePresetDracula;

  /// No description provided for @themePresetNord.
  ///
  /// In en, this message translates to:
  /// **'Nord'**
  String get themePresetNord;

  /// No description provided for @themePresetCatppuccin.
  ///
  /// In en, this message translates to:
  /// **'Catppuccin'**
  String get themePresetCatppuccin;

  /// No description provided for @themePresetTokyoNight.
  ///
  /// In en, this message translates to:
  /// **'Tokyo Night'**
  String get themePresetTokyoNight;

  /// No description provided for @themePresetGruvbox.
  ///
  /// In en, this message translates to:
  /// **'Gruvbox'**
  String get themePresetGruvbox;

  /// No description provided for @themeImport.
  ///
  /// In en, this message translates to:
  /// **'Import theme JSON'**
  String get themeImport;

  /// No description provided for @themeExport.
  ///
  /// In en, this message translates to:
  /// **'Export theme JSON'**
  String get themeExport;

  /// No description provided for @themeImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not import theme JSON'**
  String get themeImportFailed;

  /// No description provided for @themeExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export theme JSON'**
  String get themeExportFailed;

  /// No description provided for @themeCustomActive.
  ///
  /// In en, this message translates to:
  /// **'Custom theme: {name}'**
  String themeCustomActive(String name);

  /// No description provided for @hostBulkSelect.
  ///
  /// In en, this message translates to:
  /// **'Select hosts'**
  String get hostBulkSelect;

  /// No description provided for @hostBulkSelectVisible.
  ///
  /// In en, this message translates to:
  /// **'Select visible'**
  String get hostBulkSelectVisible;

  /// No description provided for @hostBulkTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit {count} hosts'**
  String hostBulkTitle(int count);

  /// No description provided for @hostBulkHelp.
  ///
  /// In en, this message translates to:
  /// **'Enable fields to change. Group moves also resolve inherited values. Review every selected host before saving.'**
  String get hostBulkHelp;

  /// No description provided for @hostBulkReview.
  ///
  /// In en, this message translates to:
  /// **'Review changes'**
  String get hostBulkReview;

  /// No description provided for @hostBulkReplaceTags.
  ///
  /// In en, this message translates to:
  /// **'Replace tags (empty clears all)'**
  String get hostBulkReplaceTags;

  /// No description provided for @hostBulkAddTags.
  ///
  /// In en, this message translates to:
  /// **'Add tags'**
  String get hostBulkAddTags;

  /// No description provided for @hostBulkRemoveTags.
  ///
  /// In en, this message translates to:
  /// **'Remove tags'**
  String get hostBulkRemoveTags;

  /// No description provided for @hostDefaultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Group defaults'**
  String get hostDefaultsTitle;

  /// No description provided for @hostDefaultsGlobal.
  ///
  /// In en, this message translates to:
  /// **'Global defaults'**
  String get hostDefaultsGlobal;

  /// No description provided for @hostDefaultsInherited.
  ///
  /// In en, this message translates to:
  /// **'Inherited'**
  String get hostDefaultsInherited;

  /// No description provided for @hostDefaultsUseInherited.
  ///
  /// In en, this message translates to:
  /// **'Use inherited value'**
  String get hostDefaultsUseInherited;

  /// No description provided for @hostDefaultsHelp.
  ///
  /// In en, this message translates to:
  /// **'Unchecked fields inherit from the parent, then global defaults. Changes also update hosts using inherited values; explicit overrides are preserved.'**
  String get hostDefaultsHelp;

  /// No description provided for @hostDefaultsInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid connection defaults. Check username, port and protocol.'**
  String get hostDefaultsInvalid;

  /// No description provided for @hostDefaultsOverride.
  ///
  /// In en, this message translates to:
  /// **'Host override'**
  String get hostDefaultsOverride;

  /// No description provided for @hostBulkChanged.
  ///
  /// In en, this message translates to:
  /// **'Hosts or defaults changed. Close this form and reopen it to review the latest values.'**
  String get hostBulkChanged;

  /// No description provided for @shortcutNextTab.
  ///
  /// In en, this message translates to:
  /// **'Next tab'**
  String get shortcutNextTab;

  /// No description provided for @shortcutRecord.
  ///
  /// In en, this message translates to:
  /// **'Record shortcut'**
  String get shortcutRecord;

  /// No description provided for @shortcutRecordHint.
  ///
  /// In en, this message translates to:
  /// **'Press a shortcut. Enter saves; Esc cancels.'**
  String get shortcutRecordHint;

  /// No description provided for @shortcutConflict.
  ///
  /// In en, this message translates to:
  /// **'Conflicts with'**
  String get shortcutConflict;

  /// No description provided for @shortcutUnsafe.
  ///
  /// In en, this message translates to:
  /// **'Use a modifier for typing keys. Ctrl+B is reserved for prefix mode.'**
  String get shortcutUnsafe;

  /// No description provided for @shortcutCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get shortcutCancel;

  /// No description provided for @shortcutSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get shortcutSave;

  /// No description provided for @shortcutRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore default'**
  String get shortcutRestore;

  /// No description provided for @shortcutRestoreAll.
  ///
  /// In en, this message translates to:
  /// **'Restore all defaults'**
  String get shortcutRestoreAll;

  /// No description provided for @shortcutPrefix.
  ///
  /// In en, this message translates to:
  /// **'Prefix key mode'**
  String get shortcutPrefix;

  /// No description provided for @shortcutPrefixHint.
  ///
  /// In en, this message translates to:
  /// **'Press Ctrl+B, then the shortcut within 2 seconds. Esc cancels.'**
  String get shortcutPrefixHint;

  /// No description provided for @shortcutPreviousTab.
  ///
  /// In en, this message translates to:
  /// **'Previous tab'**
  String get shortcutPreviousTab;

  /// No description provided for @hostExchangeTitle.
  ///
  /// In en, this message translates to:
  /// **'Host configuration JSON'**
  String get hostExchangeTitle;

  /// No description provided for @hostExchangeScope.
  ///
  /// In en, this message translates to:
  /// **'Exports connection fields, groups, tags and jump routes only. Credentials, key references, probes and preferences are excluded. Import creates new entries; configure authentication separately. Unknown fields are rejected.'**
  String get hostExchangeScope;

  /// No description provided for @hostExchangeOpen.
  ///
  /// In en, this message translates to:
  /// **'Open JSON file'**
  String get hostExchangeOpen;

  /// No description provided for @hostExchangeExport.
  ///
  /// In en, this message translates to:
  /// **'Export JSON file'**
  String get hostExchangeExport;

  /// No description provided for @hostExchangeJson.
  ///
  /// In en, this message translates to:
  /// **'Paste Salp host JSON'**
  String get hostExchangeJson;

  /// No description provided for @hostExchangePreview.
  ///
  /// In en, this message translates to:
  /// **'Validate and preview'**
  String get hostExchangePreview;

  /// No description provided for @hostExchangeApply.
  ///
  /// In en, this message translates to:
  /// **'Apply as new entries'**
  String get hostExchangeApply;

  /// No description provided for @hostExchangeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid Salp host JSON. Check version 1, required fields, ports, groups, tags and jump references. Remove unsupported or secret fields.'**
  String get hostExchangeInvalid;

  /// No description provided for @hostExchangeFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed. Check the file and vault access, then try again.'**
  String get hostExchangeFailed;

  /// No description provided for @hostExchangeExported.
  ///
  /// In en, this message translates to:
  /// **'Host configuration exported.'**
  String get hostExchangeExported;

  /// No description provided for @hostExchangeApplied.
  ///
  /// In en, this message translates to:
  /// **'New entries saved. Configure authentication before connecting.'**
  String get hostExchangeApplied;

  /// No description provided for @hostExchangeCount.
  ///
  /// In en, this message translates to:
  /// **'Preview: {hosts} hosts, {groups} groups'**
  String hostExchangeCount(int hosts, int groups);

  /// No description provided for @hostExchangeJumps.
  ///
  /// In en, this message translates to:
  /// **'Jump references: {count}'**
  String hostExchangeJumps(int count);

  /// No description provided for @filesTransferToSession.
  ///
  /// In en, this message translates to:
  /// **'Copy to another session'**
  String get filesTransferToSession;

  /// No description provided for @filesTransferConfirm.
  ///
  /// In en, this message translates to:
  /// **'Copy {count} selected file(s) to the current directory of the session selected below. Source files are kept.'**
  String filesTransferConfirm(int count);

  /// No description provided for @filesTransferNoSessions.
  ///
  /// In en, this message translates to:
  /// **'Open another SFTP session to choose a destination.'**
  String get filesTransferNoSessions;

  /// No description provided for @filesTransferContextChanged.
  ///
  /// In en, this message translates to:
  /// **'The session or directory changed. Select the destination again or reopen this dialog.'**
  String get filesTransferContextChanged;

  /// No description provided for @filesTransferStart.
  ///
  /// In en, this message translates to:
  /// **'Confirm copy'**
  String get filesTransferStart;

  /// No description provided for @filesTransferRegularOnly.
  ///
  /// In en, this message translates to:
  /// **'Only regular files can be copied between sessions.'**
  String get filesTransferRegularOnly;

  /// No description provided for @alertsTitle.
  ///
  /// In en, this message translates to:
  /// **'Server alerts'**
  String get alertsTitle;

  /// No description provided for @alertsIntro.
  ///
  /// In en, this message translates to:
  /// **'Enable servers and delivery channels, then save. Threshold alerts use your existing server limits. History is local and keeps the latest 100 alerts.'**
  String get alertsIntro;

  /// No description provided for @alertsDesktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop notifications'**
  String get alertsDesktop;

  /// No description provided for @alertsDesktopHelp.
  ///
  /// In en, this message translates to:
  /// **'Requires system notification permission and an available desktop notifier.'**
  String get alertsDesktopHelp;

  /// No description provided for @alertsWebhook.
  ///
  /// In en, this message translates to:
  /// **'Webhook'**
  String get alertsWebhook;

  /// No description provided for @alertsWebhookHelp.
  ///
  /// In en, this message translates to:
  /// **'When enabled, sends the server name, ID, alert message and time to your HTTPS endpoint.'**
  String get alertsWebhookHelp;

  /// No description provided for @alertsWebhookUrl.
  ///
  /// In en, this message translates to:
  /// **'HTTPS webhook URL (stored encrypted)'**
  String get alertsWebhookUrl;

  /// No description provided for @alertsInvalidWebhook.
  ///
  /// In en, this message translates to:
  /// **'Enter an HTTPS URL without embedded credentials or a fragment.'**
  String get alertsInvalidWebhook;

  /// No description provided for @alertsCooldown.
  ///
  /// In en, this message translates to:
  /// **'Minimum interval per server'**
  String get alertsCooldown;

  /// No description provided for @alertsSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} seconds'**
  String alertsSeconds(int seconds);

  /// No description provided for @alertsServers.
  ///
  /// In en, this message translates to:
  /// **'Enabled servers'**
  String get alertsServers;

  /// No description provided for @alertsNoServers.
  ///
  /// In en, this message translates to:
  /// **'Add a server to enable threshold alerts.'**
  String get alertsNoServers;

  /// No description provided for @alertsHistory.
  ///
  /// In en, this message translates to:
  /// **'Delivery history'**
  String get alertsHistory;

  /// No description provided for @alertsClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get alertsClearHistory;

  /// No description provided for @alertsEmptyHistory.
  ///
  /// In en, this message translates to:
  /// **'No alerts yet.'**
  String get alertsEmptyHistory;

  /// No description provided for @alertsDisabled.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get alertsDisabled;

  /// No description provided for @alertsPending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get alertsPending;

  /// No description provided for @alertsSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get alertsSent;

  /// No description provided for @alertsFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed or interrupted'**
  String get alertsFailed;

  /// No description provided for @alertsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Unlock the vault and reopen Alerts.'**
  String get alertsSaveFailed;

  /// No description provided for @alertsSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get alertsSaved;

  /// No description provided for @alertsClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get alertsClose;

  /// No description provided for @alertsSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get alertsSave;

  /// No description provided for @auxMacroMode.
  ///
  /// In en, this message translates to:
  /// **'Terminal macro'**
  String get auxMacroMode;

  /// No description provided for @auxMacroSnippetMode.
  ///
  /// In en, this message translates to:
  /// **'Plain snippet'**
  String get auxMacroSnippetMode;

  /// No description provided for @auxMacroNotice.
  ///
  /// In en, this message translates to:
  /// **'Compose locally here. Only this input is recorded after you start. Live terminals are never recorded. Editing keys are replayed; timing is not stored.'**
  String get auxMacroNotice;

  /// No description provided for @auxMacroStart.
  ///
  /// In en, this message translates to:
  /// **'Start recording'**
  String get auxMacroStart;

  /// No description provided for @auxMacroStop.
  ///
  /// In en, this message translates to:
  /// **'Stop recording'**
  String get auxMacroStop;

  /// No description provided for @auxMacroRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording local composition'**
  String get auxMacroRecording;

  /// No description provided for @auxMacroIdle.
  ///
  /// In en, this message translates to:
  /// **'Recording stopped'**
  String get auxMacroIdle;

  /// No description provided for @auxMacroComposer.
  ///
  /// In en, this message translates to:
  /// **'Local composition input'**
  String get auxMacroComposer;

  /// No description provided for @auxMacroAdd.
  ///
  /// In en, this message translates to:
  /// **'Append text'**
  String get auxMacroAdd;

  /// No description provided for @auxMacroClear.
  ///
  /// In en, this message translates to:
  /// **'Clear macro'**
  String get auxMacroClear;

  /// No description provided for @auxMacroPreview.
  ///
  /// In en, this message translates to:
  /// **'Recorded input preview'**
  String get auxMacroPreview;

  /// No description provided for @auxMacroEmpty.
  ///
  /// In en, this message translates to:
  /// **'No input composed yet'**
  String get auxMacroEmpty;

  /// No description provided for @auxMacroPlay.
  ///
  /// In en, this message translates to:
  /// **'Preview playback…'**
  String get auxMacroPlay;

  /// No description provided for @auxMacroConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm terminal macro playback'**
  String get auxMacroConfirmTitle;

  /// No description provided for @auxMacroConfirmNote.
  ///
  /// In en, this message translates to:
  /// **'This sends the input below, including editing keys, to the current session. Enter can execute commands. Check the terminal cursor and prompt before confirming. No Enter is appended.'**
  String get auxMacroConfirmNote;

  /// No description provided for @auxMacroConfirm.
  ///
  /// In en, this message translates to:
  /// **'Send macro'**
  String get auxMacroConfirm;

  /// No description provided for @auxMacroLimit.
  ///
  /// In en, this message translates to:
  /// **'Macro input is limited to 64 KiB. Stop recording and clear or shorten it.'**
  String get auxMacroLimit;

  /// No description provided for @auxMacroEnter.
  ///
  /// In en, this message translates to:
  /// **'Enter'**
  String get auxMacroEnter;

  /// No description provided for @auxMacroTab.
  ///
  /// In en, this message translates to:
  /// **'Tab'**
  String get auxMacroTab;

  /// No description provided for @auxMacroBackspace.
  ///
  /// In en, this message translates to:
  /// **'Backspace'**
  String get auxMacroBackspace;

  /// No description provided for @auxMacroLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get auxMacroLeft;

  /// No description provided for @auxMacroRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get auxMacroRight;

  /// No description provided for @remoteFilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote files'**
  String get remoteFilesTitle;

  /// No description provided for @remoteFilesConnectHint.
  ///
  /// In en, this message translates to:
  /// **'Browse FTP, WebDAV or SMB independently of terminal sessions. Requires curl for FTP/WebDAV, or smbclient on POSIX for SMB. Credentials are kept only for this connection.'**
  String get remoteFilesConnectHint;

  /// No description provided for @remoteFilesProtocol.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get remoteFilesProtocol;

  /// No description provided for @remoteFilesEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Server URL (no credentials)'**
  String get remoteFilesEndpoint;

  /// No description provided for @remoteFilesUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get remoteFilesUsername;

  /// No description provided for @remoteFilesPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get remoteFilesPassword;

  /// No description provided for @remoteFilesConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get remoteFilesConnect;

  /// No description provided for @remoteFilesDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get remoteFilesDisconnect;

  /// No description provided for @remoteFilesUp.
  ///
  /// In en, this message translates to:
  /// **'Parent'**
  String get remoteFilesUp;

  /// No description provided for @remoteFilesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get remoteFilesRefresh;

  /// No description provided for @remoteFilesUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get remoteFilesUpload;

  /// No description provided for @remoteFilesDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get remoteFilesDownload;

  /// No description provided for @remoteFilesNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get remoteFilesNewFolder;

  /// No description provided for @remoteFilesRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get remoteFilesRename;

  /// No description provided for @remoteFilesDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get remoteFilesDelete;

  /// No description provided for @remoteFilesCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get remoteFilesCancel;

  /// No description provided for @remoteFilesConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get remoteFilesConfirm;

  /// No description provided for @remoteFilesName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get remoteFilesName;

  /// No description provided for @remoteFilesEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty.'**
  String get remoteFilesEmpty;

  /// No description provided for @remoteFilesFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get remoteFilesFolder;

  /// No description provided for @remoteFilesFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get remoteFilesFile;

  /// No description provided for @remoteFilesOpen.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get remoteFilesOpen;

  /// No description provided for @remoteFilesInvalidConnection.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid server URL with no embedded credentials, query or fragment. SMB requires a share and the default port. Usernames cannot contain colons; credentials cannot contain control characters.'**
  String get remoteFilesInvalidConnection;

  /// No description provided for @remoteFilesInvalidName.
  ///
  /// In en, this message translates to:
  /// **'Use a single name without slashes, quotes, semicolons, wildcards or control characters.'**
  String get remoteFilesInvalidName;

  /// No description provided for @remoteFilesInvalidListing.
  ///
  /// In en, this message translates to:
  /// **'The server did not return a supported directory listing (FTP requires MLSD).'**
  String get remoteFilesInvalidListing;

  /// No description provided for @remoteFilesNameExists.
  ///
  /// In en, this message translates to:
  /// **'That name already exists in this folder.'**
  String get remoteFilesNameExists;

  /// No description provided for @remoteFilesOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'The operation failed. Check the connection, permissions and local file, then retry.'**
  String get remoteFilesOperationFailed;

  /// No description provided for @remoteFilesPartialDelete.
  ///
  /// In en, this message translates to:
  /// **'Some items could not be deleted. Refresh the folder before retrying.'**
  String get remoteFilesPartialDelete;

  /// No description provided for @remoteFilesBytes.
  ///
  /// In en, this message translates to:
  /// **'{size} bytes'**
  String remoteFilesBytes(int size);

  /// No description provided for @remoteFilesTransferred.
  ///
  /// In en, this message translates to:
  /// **'Transfer completed: {name}'**
  String remoteFilesTransferred(String name);

  /// No description provided for @remoteFilesDeletePrompt.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}” from the remote server? WebDAV may also delete all folder contents. FTP and SMB only delete empty folders. This cannot be undone.'**
  String remoteFilesDeletePrompt(String name);

  /// No description provided for @remoteFilesUploadPrompt.
  ///
  /// In en, this message translates to:
  /// **'Upload “{name}”? An existing remote file with this name may be overwritten.'**
  String remoteFilesUploadPrompt(String name);

  /// No description provided for @remoteFilesOverwritePrompt.
  ///
  /// In en, this message translates to:
  /// **'Replace the existing local file “{name}”?'**
  String remoteFilesOverwritePrompt(String name);

  /// No description provided for @remoteFilesToolMissing.
  ///
  /// In en, this message translates to:
  /// **'Cannot run {tool}. Install this client locally and ensure it is on PATH.'**
  String remoteFilesToolMissing(String tool);

  /// No description provided for @remoteFilesCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'{tool} failed (exit {code}). Check authentication, permissions and server support.'**
  String remoteFilesCommandFailed(String tool, int code);

  /// No description provided for @filesTrash.
  ///
  /// In en, this message translates to:
  /// **'Folder trash'**
  String get filesTrash;

  /// No description provided for @filesMoveToTrash.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get filesMoveToTrash;

  /// No description provided for @filesTrashConfirm.
  ///
  /// In en, this message translates to:
  /// **'Move this item to recoverable trash?'**
  String get filesTrashConfirm;

  /// No description provided for @filesTrashHint.
  ///
  /// In en, this message translates to:
  /// **'Items stay in .salp-trash in this remote folder. Restore here or choose a new name. Moves must be supported by the server; failures never delete the source.'**
  String get filesTrashHint;

  /// No description provided for @filesTrashEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder’s trash is empty.'**
  String get filesTrashEmpty;

  /// No description provided for @filesTrashRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get filesTrashRestore;

  /// No description provided for @filesTrashRestoreAs.
  ///
  /// In en, this message translates to:
  /// **'Restore as…'**
  String get filesTrashRestoreAs;

  /// No description provided for @filesTrashConflict.
  ///
  /// In en, this message translates to:
  /// **'That name already exists. Use Restore as… to choose another name.'**
  String get filesTrashConflict;

  /// No description provided for @filesTrashUnsafe.
  ///
  /// In en, this message translates to:
  /// **'Trash requires private directories, without symbolic links. The trash folder itself cannot be moved to trash.'**
  String get filesTrashUnsafe;

  /// No description provided for @filesTrashFailed.
  ///
  /// In en, this message translates to:
  /// **'Trash operation failed. Refresh to check the remote state; no permanent deletion was attempted.'**
  String get filesTrashFailed;

  /// No description provided for @filesDeletePermanently.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get filesDeletePermanently;

  /// No description provided for @mediaPreviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'This file is empty.'**
  String get mediaPreviewEmpty;

  /// No description provided for @mediaPreviewTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Media preview is limited to 32 MiB. Use a local application for larger files.'**
  String get mediaPreviewTooLarge;

  /// No description provided for @mediaPreviewUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This file type does not support media preview.'**
  String get mediaPreviewUnsupported;

  /// No description provided for @mediaPreviewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Preview tools are unavailable. Linux requires /usr/bin/pdftoppm for PDF and /usr/bin/ffplay for media. macOS uses Quick Look. This preview is unavailable on other platforms.'**
  String get mediaPreviewUnavailable;

  /// No description provided for @mediaPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not preview this file or page. The format may be invalid, or this PDF page may not exist.'**
  String get mediaPreviewFailed;

  /// No description provided for @mediaPreviewLoading.
  ///
  /// In en, this message translates to:
  /// **'Preparing preview'**
  String get mediaPreviewLoading;

  /// No description provided for @mediaPreviewNativeHint.
  ///
  /// In en, this message translates to:
  /// **'Open in a native preview window. Audio plays through the system output. Closing this dialog stops playback and removes the temporary file.'**
  String get mediaPreviewNativeHint;

  /// No description provided for @mediaPreviewPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get mediaPreviewPrevious;

  /// No description provided for @mediaPreviewNext.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get mediaPreviewNext;

  /// No description provided for @mediaPreviewPage.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String mediaPreviewPage(int page);

  /// No description provided for @mediaPreviewStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get mediaPreviewStop;

  /// No description provided for @mediaPreviewOpen.
  ///
  /// In en, this message translates to:
  /// **'Open preview'**
  String get mediaPreviewOpen;

  /// No description provided for @taskCenterTitle.
  ///
  /// In en, this message translates to:
  /// **'Tasks center'**
  String get taskCenterTitle;

  /// No description provided for @taskCenterSearch.
  ///
  /// In en, this message translates to:
  /// **'Filter by file or session'**
  String get taskCenterSearch;

  /// No description provided for @taskCenterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get taskCenterAll;

  /// No description provided for @taskCenterEmpty.
  ///
  /// In en, this message translates to:
  /// **'No transfers in open sessions.'**
  String get taskCenterEmpty;

  /// No description provided for @taskCenterNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No transfers match the filters.'**
  String get taskCenterNoMatches;

  /// No description provided for @taskCenterActiveProgress.
  ///
  /// In en, this message translates to:
  /// **'Active transfers'**
  String get taskCenterActiveProgress;

  /// No description provided for @taskCenterJump.
  ///
  /// In en, this message translates to:
  /// **'Go to session'**
  String get taskCenterJump;

  /// No description provided for @taskCenterCancelling.
  ///
  /// In en, this message translates to:
  /// **'Cancelling…'**
  String get taskCenterCancelling;

  /// No description provided for @taskCenterCancelTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel transfer?'**
  String get taskCenterCancelTitle;

  /// No description provided for @taskCenterCancelBody.
  ///
  /// In en, this message translates to:
  /// **'Cancel “{name}” in session “{session}”?'**
  String taskCenterCancelBody(String name, String session);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
