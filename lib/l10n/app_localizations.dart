import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_tl.dart';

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
    Locale('tl'),
  ];

  /// The name of the app, shown in the task switcher and on the home screen.
  ///
  /// In en, this message translates to:
  /// **'Siloed'**
  String get appTitle;

  /// Button inside a password box that shows the typed password.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get show;

  /// Button inside a password box that hides the typed password again.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hide;

  /// Text next to the back arrow at the top of a screen.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Added after the label of an input that may be left empty.
  ///
  /// In en, this message translates to:
  /// **'(optional)'**
  String get optional;

  /// Small line at the top of the first setup screen.
  ///
  /// In en, this message translates to:
  /// **'Step 1 of 2'**
  String get setupStep1;

  /// Back button on the recovery key screen; says which step it is.
  ///
  /// In en, this message translates to:
  /// **'Back · Step 2 of 2'**
  String get setupStep2Back;

  /// Language choice button. Stays the same in every language.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get langEnglish;

  /// Language choice button. Stays the same in every language.
  ///
  /// In en, this message translates to:
  /// **'Tagalog'**
  String get langTagalog;

  /// Title of the first setup screen.
  ///
  /// In en, this message translates to:
  /// **'Choose a master password'**
  String get setupTitle;

  /// Text under the title of the first setup screen.
  ///
  /// In en, this message translates to:
  /// **'You\'ll type it to open your documents. It never leaves this phone.'**
  String get setupIntro;

  /// Label of the master password input.
  ///
  /// In en, this message translates to:
  /// **'Master password'**
  String get masterPassword;

  /// Helper text under the new master password input. 8 is the minimum length.
  ///
  /// In en, this message translates to:
  /// **'At least 8 letters. A short sentence you\'ll remember works well.'**
  String get passwordHelper;

  /// Label of the input where the new password is typed a second time.
  ///
  /// In en, this message translates to:
  /// **'Type it again'**
  String get typeAgain;

  /// Shown when the two typed passwords are the same.
  ///
  /// In en, this message translates to:
  /// **'Both match'**
  String get bothMatch;

  /// Shown when the two typed passwords differ.
  ///
  /// In en, this message translates to:
  /// **'They don\'t match yet'**
  String get notMatching;

  /// Label of the optional password hint input.
  ///
  /// In en, this message translates to:
  /// **'Password hint'**
  String get hintLabel;

  /// Grey example text inside the empty hint input.
  ///
  /// In en, this message translates to:
  /// **'Something only you would understand'**
  String get hintPlaceholder;

  /// Helper text under the hint input.
  ///
  /// In en, this message translates to:
  /// **'Anyone holding the phone can see the hint. Don\'t write the password itself.'**
  String get hintHelper;

  /// Warning shown when the typed hint contains the typed password.
  ///
  /// In en, this message translates to:
  /// **'The hint must not contain the password.'**
  String get hintHasPassword;

  /// Button that goes to the next step.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueBtn;

  /// Text on a button while the phone is busy (checking a password takes a moment).
  ///
  /// In en, this message translates to:
  /// **'Please wait…'**
  String get pleaseWait;

  /// Title of the recovery key screen.
  ///
  /// In en, this message translates to:
  /// **'Your recovery key'**
  String get recoveryTitle;

  /// Text under the title of the recovery key screen.
  ///
  /// In en, this message translates to:
  /// **'If you forget the master password, this key opens your documents. Print it or write it down, and keep it at home, away from the phone.'**
  String get recoveryIntro;

  /// Warning box on the recovery key screen.
  ///
  /// In en, this message translates to:
  /// **'Without the password or this key, nobody can open the documents — not even you. Don\'t take a photo of it with this phone.'**
  String get recoveryWarning;

  /// Checkbox on the recovery key screen.
  ///
  /// In en, this message translates to:
  /// **'I saved the recovery key in a safe place'**
  String get recoverySaved;

  /// Label of the input where the end of the recovery key is typed back to prove it was copied.
  ///
  /// In en, this message translates to:
  /// **'Type the last 6 characters of the key'**
  String get typeBackLabel;

  /// Helper text under the type-back input.
  ///
  /// In en, this message translates to:
  /// **'This checks that you copied it correctly.'**
  String get typeBackHelper;

  /// Shown when the typed end of the key is wrong.
  ///
  /// In en, this message translates to:
  /// **'That doesn\'t match the key above.'**
  String get typeBackMismatch;

  /// Button that ends the setup.
  ///
  /// In en, this message translates to:
  /// **'Finish setup'**
  String get finishSetup;

  /// The name of the app, shown as a title on the lock screen.
  ///
  /// In en, this message translates to:
  /// **'Siloed'**
  String get appName;

  /// Line under the app name on the lock screen.
  ///
  /// In en, this message translates to:
  /// **'Locked. Your documents are safe.'**
  String get lockedLine;

  /// Button that opens the app with the typed password.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// Shown under the password input after a wrong password.
  ///
  /// In en, this message translates to:
  /// **'That password isn\'t right.'**
  String get wrongPassword;

  /// Shown after several wrong tries. The button is disabled until the wait is over.
  ///
  /// In en, this message translates to:
  /// **'{seconds, plural, =1{Too many tries. Wait 1 second.} other{Too many tries. Wait {seconds} seconds.}}'**
  String tooManyTries(int seconds);

  /// Button on the lock screen that shows the password hint.
  ///
  /// In en, this message translates to:
  /// **'Show password hint'**
  String get showHint;

  /// Shown instead of the hint when none was written.
  ///
  /// In en, this message translates to:
  /// **'No hint was set'**
  String get noHint;

  /// Warning shown under the password hint on the lock screen.
  ///
  /// In en, this message translates to:
  /// **'Anyone holding the phone can see this hint.'**
  String get hintWarningLock;

  /// Button on the lock screen that opens the recovery screen.
  ///
  /// In en, this message translates to:
  /// **'Forgot it? Use recovery key'**
  String get forgotPassword;

  /// Title of the screen where the recovery key is typed.
  ///
  /// In en, this message translates to:
  /// **'Open with your recovery key'**
  String get forgotTitle;

  /// Text under the title of the recovery screen.
  ///
  /// In en, this message translates to:
  /// **'Type the recovery key you printed or wrote down when you set up the app.'**
  String get forgotBody;

  /// Label of the recovery key input.
  ///
  /// In en, this message translates to:
  /// **'Recovery key'**
  String get recoveryKeyLabel;

  /// Helper text under the recovery key input.
  ///
  /// In en, this message translates to:
  /// **'Capital or small letters, with or without dashes.'**
  String get recoveryKeyHelper;

  /// Button that opens the documents with the typed recovery key.
  ///
  /// In en, this message translates to:
  /// **'Open documents'**
  String get openWithKey;

  /// Shown after a wrong recovery key.
  ///
  /// In en, this message translates to:
  /// **'That recovery key isn\'t right.'**
  String get wrongRecoveryKey;

  /// Shown when the typed key has the wrong length or characters.
  ///
  /// In en, this message translates to:
  /// **'A recovery key has 26 letters and numbers.'**
  String get malformedRecoveryKey;

  /// Button that starts fingerprint unlock.
  ///
  /// In en, this message translates to:
  /// **'Use fingerprint'**
  String get useFingerprint;

  /// Title of the screen where a new password is chosen after the recovery key was used.
  ///
  /// In en, this message translates to:
  /// **'Choose a new master password'**
  String get newPasswordTitle;

  /// Button that saves the new master password.
  ///
  /// In en, this message translates to:
  /// **'Save new password'**
  String get saveNewPassword;

  /// Shown when an unexpected error happens. Never shows technical details.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get somethingWrong;

  /// Title of the documents list screen.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get documentsTitle;

  /// Button that locks the app.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get lock;

  /// Caption under the big fingerprint button on the lock screen.
  ///
  /// In en, this message translates to:
  /// **'Touch the sensor on the phone'**
  String get touchSensor;

  /// Word in the divider between the fingerprint button and the password input.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get or;

  /// Settings row with a switch.
  ///
  /// In en, this message translates to:
  /// **'Unlock with fingerprint'**
  String get fingerprintUnlock;

  /// Title of the system fingerprint prompt.
  ///
  /// In en, this message translates to:
  /// **'Open Siloed'**
  String get fingerprintPromptTitle;

  /// Button on the system fingerprint prompt that closes it.
  ///
  /// In en, this message translates to:
  /// **'Use password'**
  String get fingerprintPromptCancel;

  /// Notice on the lock screen after fingerprint unlock turned itself off.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint unlock was turned off because the fingerprints on this phone changed. Use your password, then turn it on again in Settings.'**
  String get fingerprintChanged;

  /// Title of the dialog that asks for the master password before turning on fingerprint unlock.
  ///
  /// In en, this message translates to:
  /// **'Type your master password to turn on fingerprint unlock'**
  String get fingerprintConfirmTitle;

  /// Shown when the phone has no fingerprint enrolled.
  ///
  /// In en, this message translates to:
  /// **'Add a fingerprint in the phone\'s settings first.'**
  String get fingerprintNotSetUp;

  /// Button that confirms turning a setting on.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get turnOn;

  /// Button that closes a dialog without doing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Button on the documents screen, and the title of the sheet and screen that add a document.
  ///
  /// In en, this message translates to:
  /// **'Add document'**
  String get addDocument;

  /// Button in the add-document sheet: pick photos, PDFs or other files from the phone.
  ///
  /// In en, this message translates to:
  /// **'Choose from phone'**
  String get chooseFromPhone;

  /// Question after several photos were picked.
  ///
  /// In en, this message translates to:
  /// **'You picked {count} photos. Put them together as the pages of one document, or save each one as its own document?'**
  String importChoiceIntro(int count);

  /// Confirmation question before importing one picked file.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to add this document to Siloed?'**
  String get importConfirmOne;

  /// Confirmation question before importing multiple non-combinable picked files.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to add these {count} documents to Siloed?'**
  String importConfirmMany(int count);

  /// Confirm button to import one picked file.
  ///
  /// In en, this message translates to:
  /// **'Add document'**
  String get importAddOne;

  /// Confirm button to import multiple picked files as separate documents.
  ///
  /// In en, this message translates to:
  /// **'Add {count} documents'**
  String importAddMany(int count);

  /// Button: all picked photos become the pages of one document.
  ///
  /// In en, this message translates to:
  /// **'One document'**
  String get importOneDocument;

  /// Button: each picked file becomes its own document.
  ///
  /// In en, this message translates to:
  /// **'Separate documents'**
  String get importSeparate;

  /// Progress while documents are saved, one by one.
  ///
  /// In en, this message translates to:
  /// **'Saving {current} of {total}'**
  String importSavingProgress(int current, int total);

  /// Progress while several photos are saved as one document.
  ///
  /// In en, this message translates to:
  /// **'Saving your photos…'**
  String get importSavingAll;

  /// Title after an import finished.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get importDoneTitle;

  /// How many documents the import created.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 document was saved.} other{{count} documents were saved.}}'**
  String importDoneCount(int count);

  /// Shown after photos were imported: the originals in the gallery are not removed.
  ///
  /// In en, this message translates to:
  /// **'Your photos are now saved in this app. The copies in your phone gallery or Google Photos are still there until you delete them.'**
  String get importGalleryReminder;

  /// Shown when some picked files were too big to save.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file was over 100 MB and was skipped.} other{{count} files were over 100 MB and were skipped.}}'**
  String importSkippedTooBig(int count);

  /// Error when the only picked file is over 100 MB.
  ///
  /// In en, this message translates to:
  /// **'This file is too big. The limit is 100 MB.'**
  String get importTooBig;

  /// Error when an import stopped part way.
  ///
  /// In en, this message translates to:
  /// **'{saved} of {total} saved. The rest could not be saved. Please try again.'**
  String importPartial(int saved, int total);

  /// Error when an import failed before anything was saved.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Nothing was added. Please try again.'**
  String get importFailed;

  /// Button that closes the import screen.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get importDone;

  /// Top right of the Check corners screen.
  ///
  /// In en, this message translates to:
  /// **'Page {x} of {y}'**
  String pageXofY(int x, int y);

  /// Title of the Check corners screen.
  ///
  /// In en, this message translates to:
  /// **'Check the corners'**
  String get checkCorners;

  /// Line under the title of the Check corners screen.
  ///
  /// In en, this message translates to:
  /// **'Drag the circles onto the corners of the paper.'**
  String get checkCornersBody;

  /// Title of the Check corners screen when the edges were not found.
  ///
  /// In en, this message translates to:
  /// **'Find the corners'**
  String get findCorners;

  /// Line under the title when the edges were not found.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find the edges. Drag the circles onto the corners of the paper.'**
  String get findCornersBody;

  /// Screen reader label of the top-left corner handle.
  ///
  /// In en, this message translates to:
  /// **'Move top-left corner'**
  String get moveCornerTL;

  /// Screen reader label of the top-right corner handle.
  ///
  /// In en, this message translates to:
  /// **'Move top-right corner'**
  String get moveCornerTR;

  /// Screen reader label of the bottom-right corner handle.
  ///
  /// In en, this message translates to:
  /// **'Move bottom-right corner'**
  String get moveCornerBR;

  /// Screen reader label of the bottom-left corner handle.
  ///
  /// In en, this message translates to:
  /// **'Move bottom-left corner'**
  String get moveCornerBL;

  /// Label under a page thumbnail, and the page caption on the camera screen.
  ///
  /// In en, this message translates to:
  /// **'Page {n}'**
  String pageN(int n);

  /// Tile that opens the camera for one more page of the same document.
  ///
  /// In en, this message translates to:
  /// **'Add page'**
  String get addPage;

  /// Button that puts the four corners on the edges of the photo.
  ///
  /// In en, this message translates to:
  /// **'Use whole photo'**
  String get useWholePhoto;

  /// Button that turns the page a quarter turn to the right (clockwise); each tap turns it once more. Under the page picture and on Check corners.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get rotate;

  /// Screen-reader label of the Rotate button.
  ///
  /// In en, this message translates to:
  /// **'Rotate the page to the right'**
  String get rotateLabel;

  /// Button that throws away the current photo and opens the camera again.
  ///
  /// In en, this message translates to:
  /// **'Retake'**
  String get retake;

  /// Button that saves the photos taken as one document.
  ///
  /// In en, this message translates to:
  /// **'Save document'**
  String get saveDocument;

  /// Main button of the add-document sheet, and the shutter button on the camera screen.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhoto;

  /// Title when the phone has not given the app the camera permission.
  ///
  /// In en, this message translates to:
  /// **'The camera is not allowed'**
  String get cameraNotAllowedTitle;

  /// Explains how to allow the camera.
  ///
  /// In en, this message translates to:
  /// **'To take photos of your papers, this app needs to use the camera. Open the settings, choose Permissions, then allow the Camera. Photos stay on this phone.'**
  String get cameraNotAllowedBody;

  /// Button that opens the phone's settings page of this app.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettings;

  /// Shown when the camera fails for any other reason.
  ///
  /// In en, this message translates to:
  /// **'The camera could not start. Please close it and try again.'**
  String get cameraError;

  /// Shown when a photo taken cannot be opened; the photo is discarded.
  ///
  /// In en, this message translates to:
  /// **'This photo could not be read. Please take it again.'**
  String get photoUnreadable;

  /// Title of the question when Cancel is tapped after photos were taken.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Throw away this photo?} other{Throw away these photos?}}'**
  String discardPhotosTitle(int count);

  /// Body of the throw-away question.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been saved yet.'**
  String get discardPhotosBody;

  /// Button that closes the throw-away question and keeps working.
  ///
  /// In en, this message translates to:
  /// **'Keep the photos'**
  String get keepPhotos;

  /// Button that discards the photos taken.
  ///
  /// In en, this message translates to:
  /// **'Throw away'**
  String get throwAway;

  /// Button on the Check corners screen of an existing page.
  ///
  /// In en, this message translates to:
  /// **'Save corners'**
  String get saveCorners;

  /// Shown when the app locked while saving or changing a page.
  ///
  /// In en, this message translates to:
  /// **'The app locked, so nothing was saved. Please unlock and try again.'**
  String get notSavedLocked;

  /// Shown when redoing a page after a corner change failed.
  ///
  /// In en, this message translates to:
  /// **'The clean copy of this page could not be made. Your original photo is safe.'**
  String get couldNotProcessPage;

  /// Shown when a document or page was removed while the person was working on it.
  ///
  /// In en, this message translates to:
  /// **'This document is no longer there.'**
  String get documentGone;

  /// Library header button and the title of the settings screen.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Placeholder of the library search box.
  ///
  /// In en, this message translates to:
  /// **'Search words'**
  String get searchHint;

  /// Library button that opens the filters sheet, and the sheet title.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filters;

  /// The filters button when some filters are on.
  ///
  /// In en, this message translates to:
  /// **'Filters · {count}'**
  String filtersCount(int count);

  /// Accessibility label of the x on an active filter chip.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String removeFilter(String name);

  /// How many documents the library shows.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 document} other{{count} documents}}'**
  String docCount(int count);

  /// How many pages a photo document has, shown on its card in the library.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}'**
  String pageCount(int count);

  /// Library result line: the list is sorted by the date written on each document.
  ///
  /// In en, this message translates to:
  /// **'by date on document'**
  String get byDateOnDoc;

  /// Library result line: the list is sorted by the day each document was added.
  ///
  /// In en, this message translates to:
  /// **'by date added'**
  String get byDateAdded;

  /// Shown in the library while documents are being read in the background.
  ///
  /// In en, this message translates to:
  /// **'Reading documents… ({count} left)'**
  String readingDocs(int count);

  /// Badge on a library card whose page corners should be checked.
  ///
  /// In en, this message translates to:
  /// **'Needs checking'**
  String get needsChecking;

  /// Library title when nothing was added yet.
  ///
  /// In en, this message translates to:
  /// **'No documents yet'**
  String get emptyTitle;

  /// Library hint when nothing was added yet.
  ///
  /// In en, this message translates to:
  /// **'Take a photo of a receipt or choose one from your phone.'**
  String get emptyBody;

  /// Library title when the search and filters find no document.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches'**
  String get nothingMatches;

  /// Library button that removes the search words and every filter.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get clearFilters;

  /// Filters sheet button that removes the year, month and places.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clearAll;

  /// Filters sheet heading for the year chips.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get year;

  /// Filters sheet heading for the month chips.
  ///
  /// In en, this message translates to:
  /// **'Month in {year}'**
  String monthIn(int year);

  /// Filters sheet chip that shows the whole year.
  ///
  /// In en, this message translates to:
  /// **'All months'**
  String get allMonths;

  /// Filters sheet heading for the list of places (sources).
  ///
  /// In en, this message translates to:
  /// **'Where it came from'**
  String get whereFrom;

  /// Filters sheet button that shows every place, not only the biggest four.
  ///
  /// In en, this message translates to:
  /// **'Show all {count} places'**
  String showAllPlaces(int count);

  /// Filters sheet button that closes the sheet and shows the result.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show 1 document} other{Show {count} documents}}'**
  String showNDocs(int count);

  /// Disabled filters sheet button when the filters find nothing.
  ///
  /// In en, this message translates to:
  /// **'No documents match'**
  String get noDocsMatch;

  /// Shown instead of the place name for a document that has no name yet (just added).
  ///
  /// In en, this message translates to:
  /// **'No name yet'**
  String get unnamedSource;

  /// Library card without a picture: a PDF document.
  ///
  /// In en, this message translates to:
  /// **'PDF file'**
  String get placeholderPdf;

  /// Library card without a picture: a file that is not a photo or a PDF.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get placeholderFile;

  /// Library card without a picture yet: the picture is still being made.
  ///
  /// In en, this message translates to:
  /// **'Getting ready…'**
  String get placeholderPreparing;

  /// Library card without a picture because making it failed.
  ///
  /// In en, this message translates to:
  /// **'No preview'**
  String get placeholderNoPreview;

  /// Display name of the built-in category 'Receipt'; the stored key stays English.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get categoryReceipt;

  /// Display name of the built-in category 'Bill'; the stored key stays English.
  ///
  /// In en, this message translates to:
  /// **'Bill'**
  String get categoryBill;

  /// Display name of the built-in category 'ID'; the stored key stays English.
  ///
  /// In en, this message translates to:
  /// **'ID'**
  String get categoryId;

  /// Display name of the built-in category 'Warranty'; the stored key stays English.
  ///
  /// In en, this message translates to:
  /// **'Warranty'**
  String get categoryWarranty;

  /// Display name of the built-in category 'School'; the stored key stays English.
  ///
  /// In en, this message translates to:
  /// **'School'**
  String get categorySchool;

  /// Display name of the built-in category 'Other'; the stored key stays English.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get categoryOther;

  /// Left segment of the document view switch.
  ///
  /// In en, this message translates to:
  /// **'Cleaned copy'**
  String get cleanedCopy;

  /// Right segment of the document view switch.
  ///
  /// In en, this message translates to:
  /// **'Original photo'**
  String get originalPhoto;

  /// Caption under the page viewer, on every page but the last.
  ///
  /// In en, this message translates to:
  /// **'Page {x} of {y} · swipe for the next page'**
  String swipeNext(int x, int y);

  /// Caption under the page viewer for a one-page document.
  ///
  /// In en, this message translates to:
  /// **'1 page'**
  String get onePage;

  /// Date suggestion box. {raw} is the date as written on the paper, shown in bold.
  ///
  /// In en, this message translates to:
  /// **'The paper says {raw}. Is this the date?'**
  String dateSuggest(String raw);

  /// Button that accepts a suggested date.
  ///
  /// In en, this message translates to:
  /// **'Use {date}'**
  String useDate(String date);

  /// Button that opens the date picker from the suggestion box.
  ///
  /// In en, this message translates to:
  /// **'Pick another date'**
  String get pickAnotherDate;

  /// Details list: where the document came from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get from;

  /// Details list: the date written on the paper.
  ///
  /// In en, this message translates to:
  /// **'Date on document'**
  String get dateOnDoc;

  /// Value of a detail that has not been set.
  ///
  /// In en, this message translates to:
  /// **'Not set yet'**
  String get notSetYet;

  /// Details list: the total amount.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// Details list: the category of the document.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get kind;

  /// Details list: the day the document was added.
  ///
  /// In en, this message translates to:
  /// **'Added to the app'**
  String get addedToApp;

  /// Title of the details form shown right after adding documents.
  ///
  /// In en, this message translates to:
  /// **'Add details'**
  String get addDetails;

  /// Intro line on the details form after adding one document.
  ///
  /// In en, this message translates to:
  /// **'Your document is saved. Fill in what you know now, or skip this and do it later.'**
  String get detailsIntroOne;

  /// Intro line on the details form after adding two or more documents.
  ///
  /// In en, this message translates to:
  /// **'{count} documents are saved. What you fill in here goes on all of them. You can also skip this and do it later.'**
  String detailsIntroMany(int count);

  /// Button in the document view and title of the editing details form.
  ///
  /// In en, this message translates to:
  /// **'Edit details'**
  String get editDetails;

  /// Button that leaves the new-document details form without writing details.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get skipForNow;

  /// Button inside the date box on the details form.
  ///
  /// In en, this message translates to:
  /// **'Pick a date'**
  String get pickDate;

  /// Note shown under the date box while the single new document is still being processed.
  ///
  /// In en, this message translates to:
  /// **'Still reading the paper. A date found on it will show here.'**
  String get detailsReading;

  /// Warning shown above the buttons if saving the details form fails.
  ///
  /// In en, this message translates to:
  /// **'The details could not be saved. Please try again.'**
  String get detailsNotSaved;

  /// Heading of the text read from the document.
  ///
  /// In en, this message translates to:
  /// **'Words found on it'**
  String get wordsFound;

  /// Button that copies the words found.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// Button that shows all the words found.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAll;

  /// Shown while the text is being read.
  ///
  /// In en, this message translates to:
  /// **'Still reading this document…'**
  String get stillReading;

  /// Button and dialog button that move a document to the trash.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get moveToTrash;

  /// Title of the move to trash dialog.
  ///
  /// In en, this message translates to:
  /// **'Move to trash?'**
  String get trashConfirmTitle;

  /// Body of the move to trash dialog.
  ///
  /// In en, this message translates to:
  /// **'You can bring it back from Trash in Settings.'**
  String get trashConfirmBody;

  /// Line in the date suggestion box when day and month could be swapped.
  ///
  /// In en, this message translates to:
  /// **'This can be read two ways. Which one is right?'**
  String get dateTwoReadings;

  /// Date suggestion box for a document that has no stored text of the date.
  ///
  /// In en, this message translates to:
  /// **'A date was read on the paper. Is this the date?'**
  String get dateSuggestNoText;

  /// Save button of the edit sheets.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Heading over the sources used on other documents.
  ///
  /// In en, this message translates to:
  /// **'Used before'**
  String get usedBefore;

  /// Helper under the total input.
  ///
  /// In en, this message translates to:
  /// **'Numbers only, for example 1450.00'**
  String get totalHelper;

  /// Shown when reading found no text.
  ///
  /// In en, this message translates to:
  /// **'No words were found on it.'**
  String get noWordsFound;

  /// Message after copying the words found.
  ///
  /// In en, this message translates to:
  /// **'Copied. It is removed from the clipboard after 1 minute.'**
  String get copiedNote;

  /// Button that reopens the corner screen for the shown page.
  ///
  /// In en, this message translates to:
  /// **'Adjust corners'**
  String get adjustCorners;

  /// Closes the full-screen page view.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Screen reader hint of the page viewer.
  ///
  /// In en, this message translates to:
  /// **'Open full screen'**
  String get openFullScreen;

  /// Shown when a PDF cannot be drawn.
  ///
  /// In en, this message translates to:
  /// **'This PDF could not be shown.'**
  String get pdfUnreadable;

  /// Button on the document view that opens the Pages screen (reorder, remove, add).
  ///
  /// In en, this message translates to:
  /// **'Change pages'**
  String get changePages;

  /// Title of the Trash screen and its row in Settings.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get trash;

  /// Title of the screen where pages are moved, removed or added.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get pagesTitle;

  /// Button that moves a page one place earlier in the document.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get moveUp;

  /// Button that moves a page one place later in the document.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get moveDown;

  /// Button and dialog button that delete one page of a document.
  ///
  /// In en, this message translates to:
  /// **'Remove page'**
  String get removePage;

  /// Title of the remove page dialog.
  ///
  /// In en, this message translates to:
  /// **'Remove page {n}?'**
  String removePageTitle(int n);

  /// Body of the remove page dialog.
  ///
  /// In en, this message translates to:
  /// **'Its photo and cleaned copy are deleted from the app. This can\'t be undone.'**
  String get removePageBody;

  /// Shown when files picked to add pages were not all photos.
  ///
  /// In en, this message translates to:
  /// **'Only photos can be added as pages. Nothing was added.'**
  String get addPagesOnlyPhotos;

  /// How many pages were added to the document.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page was added.} other{{count} pages were added.}}'**
  String pagesAdded(int count);

  /// Note at the top of the Trash screen.
  ///
  /// In en, this message translates to:
  /// **'Documents in trash are deleted after 30 days.'**
  String get trashNote;

  /// Shown on the Trash screen when there is nothing in it.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty'**
  String get trashEmpty;

  /// Days until a trashed document is deleted for good.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day left} other{{count} days left}}'**
  String daysLeft(int count);

  /// Shown for a trashed document whose 30 days are over.
  ///
  /// In en, this message translates to:
  /// **'Deleted the next time the app is unlocked'**
  String get trashDueNow;

  /// Button that takes a document out of the trash.
  ///
  /// In en, this message translates to:
  /// **'Bring back'**
  String get bringBack;

  /// Button and dialog button that delete a trashed document for good.
  ///
  /// In en, this message translates to:
  /// **'Delete forever'**
  String get deleteForever;

  /// Title of the delete forever dialog.
  ///
  /// In en, this message translates to:
  /// **'Delete forever?'**
  String get deleteForeverTitle;

  /// Body of the delete forever dialog.
  ///
  /// In en, this message translates to:
  /// **'It is removed from this phone for good. Nobody can bring it back.'**
  String get deleteForeverBody;

  /// Message after a document was taken out of the trash.
  ///
  /// In en, this message translates to:
  /// **'It is back in Documents.'**
  String get broughtBack;

  /// Button on the recovery key screen that prints a one-page PDF of the key.
  ///
  /// In en, this message translates to:
  /// **'Print key'**
  String get printKey;

  /// Left button in the document view bottom bar.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get print;

  /// Right button in the document view bottom bar.
  ///
  /// In en, this message translates to:
  /// **'Share a copy'**
  String get shareCopy;

  /// Title of the Share a copy dialog.
  ///
  /// In en, this message translates to:
  /// **'Share a copy without the lock?'**
  String get shareTitle;

  /// Warning text in the Share a copy dialog.
  ///
  /// In en, this message translates to:
  /// **'The copy leaves the app. Anyone who gets it can read it, and the app can\'t take it back.'**
  String get shareBody;

  /// Heading above the Cleaned copy / Original photos choice.
  ///
  /// In en, this message translates to:
  /// **'Which copy?'**
  String get whichCopy;

  /// Option in Share a copy dialog for the cleaned copy with page count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Cleaned copy, 1 page} other{Cleaned copy, {count} pages}}'**
  String cleanedCopyPages(int count);

  /// Option in Share a copy and Print dialogs for the untouched original photos.
  ///
  /// In en, this message translates to:
  /// **'Original photos'**
  String get originalPhotos;

  /// Primary confirm button in the Share a copy dialog.
  ///
  /// In en, this message translates to:
  /// **'Share copy'**
  String get shareCopyBtn;

  /// Secondary confirm button in the Share a copy dialog that saves the unprotected copy via the system file saver.
  ///
  /// In en, this message translates to:
  /// **'Save to phone or USB'**
  String get saveCopyBtn;

  /// Confirmation snackbar after saving one or more unprotected copies to the phone or USB.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Saved to your phone.} other{Saved {count} files to your phone.}}'**
  String copySavedCount(int count);

  /// Title of the Print dialog.
  ///
  /// In en, this message translates to:
  /// **'Print this document'**
  String get printTitle;

  /// Muted note next to Cleaned copy in the Print dialog.
  ///
  /// In en, this message translates to:
  /// **'(clearer, uses less ink)'**
  String get cleanedCopyInk;

  /// Heading above the page selection control in the Print dialog.
  ///
  /// In en, this message translates to:
  /// **'Which pages?'**
  String get whichPages;

  /// Segment label in Print dialog for a 2-page document.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get pagesBoth;

  /// Segment label in Print dialog for a 3+ page document.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get pagesAll;

  /// Segment label in Print dialog for choosing specific pages on a 4+ page document.
  ///
  /// In en, this message translates to:
  /// **'Choose pages…'**
  String get choosePages;

  /// Helper text in the Print dialog explaining Android's print screen.
  ///
  /// In en, this message translates to:
  /// **'Next, the phone\'s print screen opens. Choose your printer there. If you pick \"Save as PDF\" instead, that file has no lock.'**
  String get printNote;

  /// Note in the Print dialog for USB-only printers.
  ///
  /// In en, this message translates to:
  /// **'Printer plugged into the computer by cable, like the Canon E410? The phone can\'t reach it.'**
  String get usbPrinterNote;

  /// Button in the Print dialog that switches to Share a copy.
  ///
  /// In en, this message translates to:
  /// **'Send a copy to the computer instead'**
  String get sendToComputer;

  /// Primary confirm button in the Print dialog.
  ///
  /// In en, this message translates to:
  /// **'Continue to print'**
  String get continueToPrint;

  /// Section heading for Backup in Settings.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backup;

  /// Explains what the encrypted backup file is.
  ///
  /// In en, this message translates to:
  /// **'One locked file with every document. Keep it on a USB drive or another computer. It opens only with your master password.'**
  String get backupBody;

  /// Shown when no backup has ever been created.
  ///
  /// In en, this message translates to:
  /// **'Last backup: never'**
  String get lastBackupNever;

  /// Shown with the formatted date of the most recent backup.
  ///
  /// In en, this message translates to:
  /// **'Last backup: {date}'**
  String lastBackupOn(String date);

  /// Button in Settings that opens the Backup screen.
  ///
  /// In en, this message translates to:
  /// **'Make a backup now'**
  String get makeBackup;

  /// Button in Settings and Setup that opens the Restore screen.
  ///
  /// In en, this message translates to:
  /// **'Restore from a backup'**
  String get restoreBackup;

  /// Title of the Backup screen.
  ///
  /// In en, this message translates to:
  /// **'Back up your documents'**
  String get backupTitle;

  /// Button that saves the encrypted backup file via Android's file saver.
  ///
  /// In en, this message translates to:
  /// **'Save to phone or USB'**
  String get backupSaveToFiles;

  /// Button that shares the encrypted backup file via Android's share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share backup file'**
  String get backupShareFile;

  /// Status line while streaming the encrypted backup file.
  ///
  /// In en, this message translates to:
  /// **'Making backup…'**
  String get backupWorking;

  /// Confirmation message after a backup file is saved or shared.
  ///
  /// In en, this message translates to:
  /// **'Backup saved. Keep this file somewhere safe, away from this phone.'**
  String get backupSaved;

  /// Message shown if the user cancels saving or sharing the backup.
  ///
  /// In en, this message translates to:
  /// **'No backup was saved.'**
  String get backupCancelled;

  /// Error message when creating or saving a backup fails.
  ///
  /// In en, this message translates to:
  /// **'Could not make a backup. Please try again.'**
  String get backupFailed;

  /// Heading of the monthly backup reminder banner on the library screen.
  ///
  /// In en, this message translates to:
  /// **'Time to back up your documents'**
  String get backupReminderTitle;

  /// Body of the backup reminder banner when no backup has been made yet.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t made a backup yet. Save a locked copy in case this phone is lost.'**
  String get backupReminderNever;

  /// Body of the backup reminder banner when the last backup is 30+ days old.
  ///
  /// In en, this message translates to:
  /// **'It has been over 30 days since your last backup.'**
  String get backupReminderOverdue;

  /// Action button on the library backup reminder banner.
  ///
  /// In en, this message translates to:
  /// **'Back up now'**
  String get backupNow;

  /// Dismisses the library backup reminder banner for the current session.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get backupLater;

  /// Title of the Restore backup screen.
  ///
  /// In en, this message translates to:
  /// **'Restore from a backup'**
  String get restoreTitle;

  /// Instructions at the top of the Restore screen.
  ///
  /// In en, this message translates to:
  /// **'Pick a .siloed backup file, then enter the master password or recovery key from that backup.'**
  String get restoreIntro;

  /// Button to open the file picker for a backup file.
  ///
  /// In en, this message translates to:
  /// **'Choose backup file'**
  String get restorePickFile;

  /// Button to pick a different backup file.
  ///
  /// In en, this message translates to:
  /// **'Choose another file'**
  String get restoreChangeFile;

  /// Shows the name of the chosen backup file.
  ///
  /// In en, this message translates to:
  /// **'File: {name}'**
  String restorePickedFile(String name);

  /// Label of the password/recovery-key field on the Restore screen.
  ///
  /// In en, this message translates to:
  /// **'Master password or recovery key'**
  String get restoreSecretLabel;

  /// Helper under the password/recovery-key field on the Restore screen.
  ///
  /// In en, this message translates to:
  /// **'Use the password or recovery key that locked this backup.'**
  String get restoreSecretHelper;

  /// Primary button that starts restoring from the chosen backup file.
  ///
  /// In en, this message translates to:
  /// **'Restore documents'**
  String get restoreAction;

  /// Status line while verifying and restoring a backup.
  ///
  /// In en, this message translates to:
  /// **'Restoring documents…'**
  String get restoreWorking;

  /// Error when the password or recovery key is wrong for the backup file.
  ///
  /// In en, this message translates to:
  /// **'That password or recovery key didn\'t unlock this backup.'**
  String get restoreWrongSecret;

  /// Error when the chosen file is corrupt or not a Siloed backup.
  ///
  /// In en, this message translates to:
  /// **'This file is damaged or not a Siloed backup.'**
  String get restoreCorrupt;

  /// Confirmation dialog title when restoring over an existing vault.
  ///
  /// In en, this message translates to:
  /// **'Replace current documents?'**
  String get restoreReplaceTitle;

  /// Warning explaining that restoring from Settings overwrites the current vault.
  ///
  /// In en, this message translates to:
  /// **'Restoring a backup replaces every document currently on this phone. Documents added after that backup will be lost.'**
  String get restoreReplaceBody;

  /// Confirm button in the replace-vault warning dialog.
  ///
  /// In en, this message translates to:
  /// **'Replace and restore'**
  String get restoreReplaceConfirm;

  /// Settings heading for language selection; stays bilingual in all languages.
  ///
  /// In en, this message translates to:
  /// **'Language · Wika'**
  String get languageHeading;

  /// Settings heading for the date basis radio group.
  ///
  /// In en, this message translates to:
  /// **'Show and sort documents by'**
  String get sortHeading;

  /// Radio option to sort and display documents by the date written on the paper.
  ///
  /// In en, this message translates to:
  /// **'Date on the document'**
  String get sortDateOnDoc;

  /// Helper under the Date on the document radio option.
  ///
  /// In en, this message translates to:
  /// **'If a paper has no date, the day it was added is used.'**
  String get sortDateOnDocHelp;

  /// Radio option to sort and display documents by the date added.
  ///
  /// In en, this message translates to:
  /// **'Date added to the app'**
  String get sortDateAdded;

  /// Settings section heading for security controls.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get security;

  /// Settings row label for auto-lock timeout.
  ///
  /// In en, this message translates to:
  /// **'Lock when not used for'**
  String get lockAfter;

  /// Auto-lock option: 30 seconds.
  ///
  /// In en, this message translates to:
  /// **'30 seconds'**
  String get autoLock30s;

  /// Auto-lock option: 1 minute.
  ///
  /// In en, this message translates to:
  /// **'1 minute'**
  String get autoLock1m;

  /// Auto-lock option: 3 minutes (default).
  ///
  /// In en, this message translates to:
  /// **'3 minutes'**
  String get autoLock3m;

  /// Auto-lock option: 5 minutes.
  ///
  /// In en, this message translates to:
  /// **'5 minutes'**
  String get autoLock5m;

  /// Fallback auto-lock label for a non-preset timeout in seconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} seconds'**
  String autoLockCustomSeconds(int seconds);

  /// Settings row and screen title for changing the master password.
  ///
  /// In en, this message translates to:
  /// **'Change master password'**
  String get changePassword;

  /// Input label for the current master password.
  ///
  /// In en, this message translates to:
  /// **'Current master password'**
  String get currentPassword;

  /// Notice shown in Settings after changing the master password.
  ///
  /// In en, this message translates to:
  /// **'Master password changed.'**
  String get passwordChanged;

  /// Settings row and screen title for generating a new recovery key.
  ///
  /// In en, this message translates to:
  /// **'Print a new recovery key'**
  String get printNewKey;

  /// Intro text on the first step of Print a new recovery key.
  ///
  /// In en, this message translates to:
  /// **'Type your master password to make a new recovery key. Once you confirm the new key, your old recovery key will stop working.'**
  String get newKeyIntro;

  /// Notice shown in Settings after confirming a new recovery key.
  ///
  /// In en, this message translates to:
  /// **'New recovery key saved.'**
  String get recoveryKeyUpdated;

  /// Message shown on the Unlock screen after auto-lock triggered due to inactivity.
  ///
  /// In en, this message translates to:
  /// **'Siloed locked automatically after being unused to keep your documents safe.'**
  String get lockedAutoIdle;

  /// Confirmation dialog title when the user taps Lock in the Library header.
  ///
  /// In en, this message translates to:
  /// **'Lock Siloed?'**
  String get lockConfirmTitle;

  /// Confirmation dialog body when locking manually.
  ///
  /// In en, this message translates to:
  /// **'You\'ll need your master password to open your documents again.'**
  String get lockConfirmBody;

  /// Settings row and screen title for managing document categories.
  ///
  /// In en, this message translates to:
  /// **'Kinds of documents'**
  String get documentKinds;

  /// Summary count shown on the Kinds of documents row in Settings.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 kind} other{{count} kinds}}'**
  String kindCount(int count);

  /// Button and dialog title for adding a custom document category.
  ///
  /// In en, this message translates to:
  /// **'Add a kind'**
  String get addKind;

  /// Button that renames a document category.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get renameKind;

  /// Dialog title for renaming a document category.
  ///
  /// In en, this message translates to:
  /// **'Rename kind'**
  String get renameKindTitle;

  /// Button that deletes an unused document category.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteKind;

  /// Confirmation dialog title for deleting an unused category.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteKindTitle(String name);

  /// Confirmation dialog body when deleting an unused category.
  ///
  /// In en, this message translates to:
  /// **'No documents use this kind right now.'**
  String get deleteKindBody;

  /// Input label when adding or renaming a category.
  ///
  /// In en, this message translates to:
  /// **'Kind name'**
  String get kindNameLabel;

  /// Validation message when category name is blank.
  ///
  /// In en, this message translates to:
  /// **'Enter a name.'**
  String get kindNameEmpty;

  /// Validation message when category name duplicates an existing one.
  ///
  /// In en, this message translates to:
  /// **'That kind already exists.'**
  String get kindNameDuplicate;

  /// Caption on a category row showing how many documents currently use it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Used by 1 document} other{Used by {count} documents}}'**
  String kindInUse(int count);

  /// Caption on a category row when 0 documents use it.
  ///
  /// In en, this message translates to:
  /// **'Not used by any document'**
  String get kindUnused;

  /// Settings section heading for Normal (1.0x) vs Large (1.3x) text size.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSizeHeading;

  /// Segmented option for normal 1.0x text size.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get textSizeNormal;

  /// Segmented option for larger 1.3x text size.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get textSizeLarge;

  /// Helper caption under the Text size switch in Settings.
  ///
  /// In en, this message translates to:
  /// **'Normal is 1.0×. Large makes words bigger (1.3×).'**
  String get textSizeHelper;

  /// Notice on the Unlock screen when the user shared a PDF to Siloed while the vault was locked.
  ///
  /// In en, this message translates to:
  /// **'A shared PDF is waiting. Unlock to import it.'**
  String get sharedPdfWaiting;

  /// Warning shown when a non-PDF file is shared into Siloed.
  ///
  /// In en, this message translates to:
  /// **'Only PDF files can be imported this way. Nothing was added.'**
  String get sharedOnlyPdf;

  /// Warning shown when a shared PDF file cannot be read from the share intent.
  ///
  /// In en, this message translates to:
  /// **'This shared file could not be read. Please try again.'**
  String get sharedUnreadable;

  /// Notice shown when a PDF is shared to Siloed before initial setup is complete.
  ///
  /// In en, this message translates to:
  /// **'Finish setting up Siloed first, then share the PDF again.'**
  String get sharedSetupFirst;

  /// Info box note on the Details screen when metadata from a shared PDF pre-filled some inputs.
  ///
  /// In en, this message translates to:
  /// **'Some details were filled in from the shared file. Check them before saving.'**
  String get detailsPrefilledNote;

  /// Button in the library bar that enters multi-select mode.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get selectDocs;

  /// Heading in the library selection bar showing how many documents are selected.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// Action in the library selection bar that selects all currently visible documents.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// Action in the library selection bar that clears the current selection.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearSelection;

  /// Primary button in the library selection bar that moves selected documents to trash.
  ///
  /// In en, this message translates to:
  /// **'Move to trash ({count})'**
  String moveToTrashCount(int count);

  /// Confirmation dialog title when moving selected documents to trash.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Move 1 document to trash?} other{Move {count} documents to trash?}}'**
  String trashManyConfirmTitle(int count);

  /// Confirmation snackbar shown after moving selected documents to trash.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Moved 1 document to trash.} other{Moved {count} documents to trash.}}'**
  String movedToTrashCount(int count);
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
      <String>['en', 'tl'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'tl':
      return AppLocalizationsTl();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
