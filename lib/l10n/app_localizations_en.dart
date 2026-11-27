// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Siloed';

  @override
  String get show => 'Show';

  @override
  String get hide => 'Hide';

  @override
  String get back => 'Back';

  @override
  String get optional => '(optional)';

  @override
  String get setupStep1 => 'Step 1 of 2';

  @override
  String get setupStep2Back => 'Back · Step 2 of 2';

  @override
  String get langEnglish => 'English';

  @override
  String get langTagalog => 'Tagalog';

  @override
  String get setupTitle => 'Choose a master password';

  @override
  String get setupIntro =>
      'You\'ll type it to open your documents. It never leaves this phone.';

  @override
  String get masterPassword => 'Master password';

  @override
  String get passwordHelper =>
      'At least 8 letters. A short sentence you\'ll remember works well.';

  @override
  String get typeAgain => 'Type it again';

  @override
  String get bothMatch => 'Both match';

  @override
  String get notMatching => 'They don\'t match yet';

  @override
  String get hintLabel => 'Password hint';

  @override
  String get hintPlaceholder => 'Something only you would understand';

  @override
  String get hintHelper =>
      'Anyone holding the phone can see the hint. Don\'t write the password itself.';

  @override
  String get hintHasPassword => 'The hint must not contain the password.';

  @override
  String get continueBtn => 'Continue';

  @override
  String get pleaseWait => 'Please wait…';

  @override
  String get recoveryTitle => 'Your recovery key';

  @override
  String get recoveryIntro =>
      'If you forget the master password, this key opens your documents. Print it or write it down, and keep it at home, away from the phone.';

  @override
  String get recoveryWarning =>
      'Without the password or this key, nobody can open the documents — not even you. Don\'t take a photo of it with this phone.';

  @override
  String get recoverySaved => 'I saved the recovery key in a safe place';

  @override
  String get typeBackLabel => 'Type the last 6 characters of the key';

  @override
  String get typeBackHelper => 'This checks that you copied it correctly.';

  @override
  String get typeBackMismatch => 'That doesn\'t match the key above.';

  @override
  String get finishSetup => 'Finish setup';

  @override
  String get appName => 'Siloed';

  @override
  String get lockedLine => 'Locked. Your documents are safe.';

  @override
  String get unlock => 'Unlock';

  @override
  String get wrongPassword => 'That password isn\'t right.';

  @override
  String tooManyTries(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Too many tries. Wait $seconds seconds.',
      one: 'Too many tries. Wait 1 second.',
    );
    return '$_temp0';
  }

  @override
  String get showHint => 'Show password hint';

  @override
  String get noHint => 'No hint was set';

  @override
  String get hintWarningLock => 'Anyone holding the phone can see this hint.';

  @override
  String get forgotPassword => 'Forgot it? Use recovery key';

  @override
  String get forgotTitle => 'Open with your recovery key';

  @override
  String get forgotBody =>
      'Type the recovery key you printed or wrote down when you set up the app.';

  @override
  String get recoveryKeyLabel => 'Recovery key';

  @override
  String get recoveryKeyHelper =>
      'Capital or small letters, with or without dashes.';

  @override
  String get openWithKey => 'Open documents';

  @override
  String get wrongRecoveryKey => 'That recovery key isn\'t right.';

  @override
  String get malformedRecoveryKey =>
      'A recovery key has 26 letters and numbers.';

  @override
  String get useFingerprint => 'Use fingerprint';

  @override
  String get newPasswordTitle => 'Choose a new master password';

  @override
  String get saveNewPassword => 'Save new password';

  @override
  String get somethingWrong => 'Something went wrong. Please try again.';

  @override
  String get documentsTitle => 'Documents';

  @override
  String get lock => 'Lock';

  @override
  String get touchSensor => 'Touch the sensor on the phone';

  @override
  String get or => 'or';

  @override
  String get fingerprintUnlock => 'Unlock with fingerprint';

  @override
  String get fingerprintPromptTitle => 'Open Siloed';

  @override
  String get fingerprintPromptCancel => 'Use password';

  @override
  String get fingerprintChanged =>
      'Fingerprint unlock was turned off because the fingerprints on this phone changed. Use your password, then turn it on again in Settings.';

  @override
  String get fingerprintConfirmTitle =>
      'Type your master password to turn on fingerprint unlock';

  @override
  String get fingerprintNotSetUp =>
      'Add a fingerprint in the phone\'s settings first.';

  @override
  String get turnOn => 'Turn on';

  @override
  String get cancel => 'Cancel';

  @override
  String get addDocument => 'Add document';

  @override
  String get chooseFromPhone => 'Choose from phone';

  @override
  String importChoiceIntro(int count) {
    return 'You picked $count photos. Put them together as the pages of one document, or save each one as its own document?';
  }

  @override
  String get importConfirmOne =>
      'Are you sure you want to add this document to Siloed?';

  @override
  String importConfirmMany(int count) {
    return 'Are you sure you want to add these $count documents to Siloed?';
  }

  @override
  String get importAddOne => 'Add document';

  @override
  String importAddMany(int count) {
    return 'Add $count documents';
  }

  @override
  String get importOneDocument => 'One document';

  @override
  String get importSeparate => 'Separate documents';

  @override
  String importSavingProgress(int current, int total) {
    return 'Saving $current of $total';
  }

  @override
  String get importSavingAll => 'Saving your photos…';

  @override
  String get importDoneTitle => 'Saved';

  @override
  String importDoneCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents were saved.',
      one: '1 document was saved.',
    );
    return '$_temp0';
  }

  @override
  String get importGalleryReminder =>
      'Your photos are now saved in this app. The copies in your phone gallery or Google Photos are still there until you delete them.';

  @override
  String importSkippedTooBig(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files were over 100 MB and were skipped.',
      one: '1 file was over 100 MB and was skipped.',
    );
    return '$_temp0';
  }

  @override
  String get importTooBig => 'This file is too big. The limit is 100 MB.';

  @override
  String importPartial(int saved, int total) {
    return '$saved of $total saved. The rest could not be saved. Please try again.';
  }

  @override
  String get importFailed =>
      'Could not save. Nothing was added. Please try again.';

  @override
  String get importDone => 'Done';

  @override
  String pageXofY(int x, int y) {
    return 'Page $x of $y';
  }

  @override
  String get checkCorners => 'Check the corners';

  @override
  String get checkCornersBody =>
      'Drag the circles onto the corners of the paper.';

  @override
  String get findCorners => 'Find the corners';

  @override
  String get findCornersBody =>
      'We couldn\'t find the edges. Drag the circles onto the corners of the paper.';

  @override
  String get moveCornerTL => 'Move top-left corner';

  @override
  String get moveCornerTR => 'Move top-right corner';

  @override
  String get moveCornerBR => 'Move bottom-right corner';

  @override
  String get moveCornerBL => 'Move bottom-left corner';

  @override
  String pageN(int n) {
    return 'Page $n';
  }

  @override
  String get addPage => 'Add page';

  @override
  String get useWholePhoto => 'Use whole photo';

  @override
  String get rotate => 'Rotate';

  @override
  String get rotateLabel => 'Rotate the page to the right';

  @override
  String get retake => 'Retake';

  @override
  String get saveDocument => 'Save document';

  @override
  String get takePhoto => 'Take a photo';

  @override
  String get cameraNotAllowedTitle => 'The camera is not allowed';

  @override
  String get cameraNotAllowedBody =>
      'To take photos of your papers, this app needs to use the camera. Open the settings, choose Permissions, then allow the Camera. Photos stay on this phone.';

  @override
  String get openSettings => 'Open settings';

  @override
  String get cameraError =>
      'The camera could not start. Please close it and try again.';

  @override
  String get photoUnreadable =>
      'This photo could not be read. Please take it again.';

  @override
  String discardPhotosTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Throw away these photos?',
      one: 'Throw away this photo?',
    );
    return '$_temp0';
  }

  @override
  String get discardPhotosBody => 'Nothing has been saved yet.';

  @override
  String get keepPhotos => 'Keep the photos';

  @override
  String get throwAway => 'Throw away';

  @override
  String get saveCorners => 'Save corners';

  @override
  String get notSavedLocked =>
      'The app locked, so nothing was saved. Please unlock and try again.';

  @override
  String get couldNotProcessPage =>
      'The clean copy of this page could not be made. Your original photo is safe.';

  @override
  String get documentGone => 'This document is no longer there.';

  @override
  String get settings => 'Settings';

  @override
  String get searchHint => 'Search words';

  @override
  String get filters => 'Filters';

  @override
  String filtersCount(int count) {
    return 'Filters · $count';
  }

  @override
  String removeFilter(String name) {
    return 'Remove $name';
  }

  @override
  String docCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
    );
    return '$_temp0';
  }

  @override
  String pageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0';
  }

  @override
  String get byDateOnDoc => 'by date on document';

  @override
  String get byDateAdded => 'by date added';

  @override
  String readingDocs(int count) {
    return 'Reading documents… ($count left)';
  }

  @override
  String get needsChecking => 'Needs checking';

  @override
  String get emptyTitle => 'No documents yet';

  @override
  String get emptyBody =>
      'Take a photo of a receipt or choose one from your phone.';

  @override
  String get nothingMatches => 'Nothing matches';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get clearAll => 'Clear all';

  @override
  String get year => 'Year';

  @override
  String monthIn(int year) {
    return 'Month in $year';
  }

  @override
  String get allMonths => 'All months';

  @override
  String get whereFrom => 'Where it came from';

  @override
  String showAllPlaces(int count) {
    return 'Show all $count places';
  }

  @override
  String showNDocs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count documents',
      one: 'Show 1 document',
    );
    return '$_temp0';
  }

  @override
  String get noDocsMatch => 'No documents match';

  @override
  String get unnamedSource => 'No name yet';

  @override
  String get placeholderPdf => 'PDF file';

  @override
  String get placeholderFile => 'File';

  @override
  String get placeholderPreparing => 'Getting ready…';

  @override
  String get placeholderNoPreview => 'No preview';

  @override
  String get categoryReceipt => 'Receipt';

  @override
  String get categoryBill => 'Bill';

  @override
  String get categoryId => 'ID';

  @override
  String get categoryWarranty => 'Warranty';

  @override
  String get categorySchool => 'School';

  @override
  String get categoryOther => 'Other';

  @override
  String get cleanedCopy => 'Cleaned copy';

  @override
  String get originalPhoto => 'Original photo';

  @override
  String swipeNext(int x, int y) {
    return 'Page $x of $y · swipe for the next page';
  }

  @override
  String get onePage => '1 page';

  @override
  String dateSuggest(String raw) {
    return 'The paper says $raw. Is this the date?';
  }

  @override
  String useDate(String date) {
    return 'Use $date';
  }

  @override
  String get pickAnotherDate => 'Pick another date';

  @override
  String get from => 'From';

  @override
  String get dateOnDoc => 'Date on document';

  @override
  String get notSetYet => 'Not set yet';

  @override
  String get total => 'Total';

  @override
  String get kind => 'Kind';

  @override
  String get addedToApp => 'Added to the app';

  @override
  String get addDetails => 'Add details';

  @override
  String get detailsIntroOne =>
      'Your document is saved. Fill in what you know now, or skip this and do it later.';

  @override
  String detailsIntroMany(int count) {
    return '$count documents are saved. What you fill in here goes on all of them. You can also skip this and do it later.';
  }

  @override
  String get editDetails => 'Edit details';

  @override
  String get skipForNow => 'Skip for now';

  @override
  String get pickDate => 'Pick a date';

  @override
  String get detailsReading =>
      'Still reading the paper. A date found on it will show here.';

  @override
  String get detailsNotSaved =>
      'The details could not be saved. Please try again.';

  @override
  String get wordsFound => 'Words found on it';

  @override
  String get copy => 'Copy';

  @override
  String get showAll => 'Show all';

  @override
  String get stillReading => 'Still reading this document…';

  @override
  String get moveToTrash => 'Move to trash';

  @override
  String get trashConfirmTitle => 'Move to trash?';

  @override
  String get trashConfirmBody =>
      'You can bring it back from Trash in Settings.';

  @override
  String get dateTwoReadings =>
      'This can be read two ways. Which one is right?';

  @override
  String get dateSuggestNoText =>
      'A date was read on the paper. Is this the date?';

  @override
  String get save => 'Save';

  @override
  String get usedBefore => 'Used before';

  @override
  String get totalHelper => 'Numbers only, for example 1450.00';

  @override
  String get noWordsFound => 'No words were found on it.';

  @override
  String get copiedNote =>
      'Copied. It is removed from the clipboard after 1 minute.';

  @override
  String get adjustCorners => 'Adjust corners';

  @override
  String get close => 'Close';

  @override
  String get openFullScreen => 'Open full screen';

  @override
  String get pdfUnreadable => 'This PDF could not be shown.';

  @override
  String get changePages => 'Change pages';

  @override
  String get trash => 'Trash';

  @override
  String get pagesTitle => 'Pages';

  @override
  String get moveUp => 'Move up';

  @override
  String get moveDown => 'Move down';

  @override
  String get removePage => 'Remove page';

  @override
  String removePageTitle(int n) {
    return 'Remove page $n?';
  }

  @override
  String get removePageBody =>
      'Its photo and cleaned copy are deleted from the app. This can\'t be undone.';

  @override
  String get addPagesOnlyPhotos =>
      'Only photos can be added as pages. Nothing was added.';

  @override
  String pagesAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages were added.',
      one: '1 page was added.',
    );
    return '$_temp0';
  }

  @override
  String get trashNote => 'Documents in trash are deleted after 30 days.';

  @override
  String get trashEmpty => 'Trash is empty';

  @override
  String daysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days left',
      one: '1 day left',
    );
    return '$_temp0';
  }

  @override
  String get trashDueNow => 'Deleted the next time the app is unlocked';

  @override
  String get bringBack => 'Bring back';

  @override
  String get deleteForever => 'Delete forever';

  @override
  String get deleteForeverTitle => 'Delete forever?';

  @override
  String get deleteForeverBody =>
      'It is removed from this phone for good. Nobody can bring it back.';

  @override
  String get broughtBack => 'It is back in Documents.';

  @override
  String get printKey => 'Print key';

  @override
  String get print => 'Print';

  @override
  String get shareCopy => 'Share a copy';

  @override
  String get shareTitle => 'Share a copy without the lock?';

  @override
  String get shareBody =>
      'The copy leaves the app. Anyone who gets it can read it, and the app can\'t take it back.';

  @override
  String get whichCopy => 'Which copy?';

  @override
  String cleanedCopyPages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cleaned copy, $count pages',
      one: 'Cleaned copy, 1 page',
    );
    return '$_temp0';
  }

  @override
  String get originalPhotos => 'Original photos';

  @override
  String get shareCopyBtn => 'Share copy';

  @override
  String get saveCopyBtn => 'Save to phone or USB';

  @override
  String copySavedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Saved $count files to your phone.',
      one: 'Saved to your phone.',
    );
    return '$_temp0';
  }

  @override
  String get printTitle => 'Print this document';

  @override
  String get cleanedCopyInk => '(clearer, uses less ink)';

  @override
  String get whichPages => 'Which pages?';

  @override
  String get pagesBoth => 'Both';

  @override
  String get pagesAll => 'All';

  @override
  String get choosePages => 'Choose pages…';

  @override
  String get printNote =>
      'Next, the phone\'s print screen opens. Choose your printer there. If you pick \"Save as PDF\" instead, that file has no lock.';

  @override
  String get usbPrinterNote =>
      'Printer plugged into the computer by cable, like the Canon E410? The phone can\'t reach it.';

  @override
  String get sendToComputer => 'Send a copy to the computer instead';

  @override
  String get continueToPrint => 'Continue to print';

  @override
  String get backup => 'Backup';

  @override
  String get backupBody =>
      'One locked file with every document. Keep it on a USB drive or another computer. It opens only with your master password.';

  @override
  String get lastBackupNever => 'Last backup: never';

  @override
  String lastBackupOn(String date) {
    return 'Last backup: $date';
  }

  @override
  String get makeBackup => 'Make a backup now';

  @override
  String get restoreBackup => 'Restore from a backup';

  @override
  String get backupTitle => 'Back up your documents';

  @override
  String get backupSaveToFiles => 'Save to phone or USB';

  @override
  String get backupShareFile => 'Share backup file';

  @override
  String get backupWorking => 'Making backup…';

  @override
  String get backupSaved =>
      'Backup saved. Keep this file somewhere safe, away from this phone.';

  @override
  String get backupCancelled => 'No backup was saved.';

  @override
  String get backupFailed => 'Could not make a backup. Please try again.';

  @override
  String get backupReminderTitle => 'Time to back up your documents';

  @override
  String get backupReminderNever =>
      'You haven\'t made a backup yet. Save a locked copy in case this phone is lost.';

  @override
  String get backupReminderOverdue =>
      'It has been over 30 days since your last backup.';

  @override
  String get backupNow => 'Back up now';

  @override
  String get backupLater => 'Later';

  @override
  String get restoreTitle => 'Restore from a backup';

  @override
  String get restoreIntro =>
      'Pick a .siloed backup file, then enter the master password or recovery key from that backup.';

  @override
  String get restorePickFile => 'Choose backup file';

  @override
  String get restoreChangeFile => 'Choose another file';

  @override
  String restorePickedFile(String name) {
    return 'File: $name';
  }

  @override
  String get restoreSecretLabel => 'Master password or recovery key';

  @override
  String get restoreSecretHelper =>
      'Use the password or recovery key that locked this backup.';

  @override
  String get restoreAction => 'Restore documents';

  @override
  String get restoreWorking => 'Restoring documents…';

  @override
  String get restoreWrongSecret =>
      'That password or recovery key didn\'t unlock this backup.';

  @override
  String get restoreCorrupt => 'This file is damaged or not a Siloed backup.';

  @override
  String get restoreReplaceTitle => 'Replace current documents?';

  @override
  String get restoreReplaceBody =>
      'Restoring a backup replaces every document currently on this phone. Documents added after that backup will be lost.';

  @override
  String get restoreReplaceConfirm => 'Replace and restore';

  @override
  String get languageHeading => 'Language · Wika';

  @override
  String get sortHeading => 'Show and sort documents by';

  @override
  String get sortDateOnDoc => 'Date on the document';

  @override
  String get sortDateOnDocHelp =>
      'If a paper has no date, the day it was added is used.';

  @override
  String get sortDateAdded => 'Date added to the app';

  @override
  String get security => 'Security';

  @override
  String get lockAfter => 'Lock when not used for';

  @override
  String get autoLock30s => '30 seconds';

  @override
  String get autoLock1m => '1 minute';

  @override
  String get autoLock3m => '3 minutes';

  @override
  String get autoLock5m => '5 minutes';

  @override
  String autoLockCustomSeconds(int seconds) {
    return '$seconds seconds';
  }

  @override
  String get changePassword => 'Change master password';

  @override
  String get currentPassword => 'Current master password';

  @override
  String get passwordChanged => 'Master password changed.';

  @override
  String get printNewKey => 'Print a new recovery key';

  @override
  String get newKeyIntro =>
      'Type your master password to make a new recovery key. Once you confirm the new key, your old recovery key will stop working.';

  @override
  String get recoveryKeyUpdated => 'New recovery key saved.';

  @override
  String get lockedAutoIdle =>
      'Siloed locked automatically after being unused to keep your documents safe.';

  @override
  String get lockConfirmTitle => 'Lock Siloed?';

  @override
  String get lockConfirmBody =>
      'You\'ll need your master password to open your documents again.';

  @override
  String get documentKinds => 'Kinds of documents';

  @override
  String kindCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kinds',
      one: '1 kind',
    );
    return '$_temp0';
  }

  @override
  String get addKind => 'Add a kind';

  @override
  String get renameKind => 'Rename';

  @override
  String get renameKindTitle => 'Rename kind';

  @override
  String get deleteKind => 'Delete';

  @override
  String deleteKindTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get deleteKindBody => 'No documents use this kind right now.';

  @override
  String get kindNameLabel => 'Kind name';

  @override
  String get kindNameEmpty => 'Enter a name.';

  @override
  String get kindNameDuplicate => 'That kind already exists.';

  @override
  String kindInUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Used by $count documents',
      one: 'Used by 1 document',
    );
    return '$_temp0';
  }

  @override
  String get kindUnused => 'Not used by any document';

  @override
  String get textSizeHeading => 'Text size';

  @override
  String get textSizeNormal => 'Normal';

  @override
  String get textSizeLarge => 'Large';

  @override
  String get textSizeHelper =>
      'Normal is 1.0×. Large makes words bigger (1.3×).';

  @override
  String get sharedPdfWaiting =>
      'A shared PDF is waiting. Unlock to import it.';

  @override
  String get sharedOnlyPdf =>
      'Only PDF files can be imported this way. Nothing was added.';

  @override
  String get sharedUnreadable =>
      'This shared file could not be read. Please try again.';

  @override
  String get sharedSetupFirst =>
      'Finish setting up Siloed first, then share the PDF again.';

  @override
  String get detailsPrefilledNote =>
      'Some details were filled in from the shared file. Check them before saving.';

  @override
  String get selectDocs => 'Select';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get selectAll => 'Select all';

  @override
  String get clearSelection => 'Clear';

  @override
  String moveToTrashCount(int count) {
    return 'Move to trash ($count)';
  }

  @override
  String trashManyConfirmTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Move $count documents to trash?',
      one: 'Move 1 document to trash?',
    );
    return '$_temp0';
  }

  @override
  String movedToTrashCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Moved $count documents to trash.',
      one: 'Moved 1 document to trash.',
    );
    return '$_temp0';
  }
}
