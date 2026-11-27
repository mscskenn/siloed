// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Tagalog (`tl`).
class AppLocalizationsTl extends AppLocalizations {
  AppLocalizationsTl([String locale = 'tl']) : super(locale);

  @override
  String get appTitle => 'Siloed';

  @override
  String get show => 'Ipakita';

  @override
  String get hide => 'Itago';

  @override
  String get back => 'Bumalik';

  @override
  String get optional => '(hindi kailangan)';

  @override
  String get setupStep1 => 'Hakbang 1 sa 2';

  @override
  String get setupStep2Back => 'Bumalik · Hakbang 2 sa 2';

  @override
  String get langEnglish => 'English';

  @override
  String get langTagalog => 'Tagalog';

  @override
  String get setupTitle => 'Pumili ng master password';

  @override
  String get setupIntro =>
      'Ito ang ita-type mo para mabuksan ang mga dokumento mo. Hindi ito lalabas sa teleponong ito.';

  @override
  String get masterPassword => 'Master password';

  @override
  String get passwordHelper =>
      'Hindi bababa sa 8 letra. Mainam ang maikling pangungusap na madali mong maaalala.';

  @override
  String get typeAgain => 'I-type ulit';

  @override
  String get bothMatch => 'Magkapareho na';

  @override
  String get notMatching => 'Hindi pa magkapareho';

  @override
  String get hintLabel => 'Pahiwatig sa password';

  @override
  String get hintPlaceholder => 'Isang bagay na ikaw lang ang makakaintindi';

  @override
  String get hintHelper =>
      'Makikita ng sinumang may hawak ng telepono ang pahiwatig. Huwag isulat dito ang mismong password.';

  @override
  String get hintHasPassword => 'Hindi dapat nasa pahiwatig ang password.';

  @override
  String get continueBtn => 'Magpatuloy';

  @override
  String get pleaseWait => 'Sandali lang…';

  @override
  String get recoveryTitle => 'Ang recovery key mo';

  @override
  String get recoveryIntro =>
      'Kapag nakalimutan mo ang master password, mabubuksan ng key na ito ang mga dokumento mo. I-print o isulat ito, at itago sa bahay, malayo sa telepono.';

  @override
  String get recoveryWarning =>
      'Kung wala ang password o ang key na ito, walang makakabukas ng mga dokumento — kahit ikaw. Huwag itong kunan ng litrato gamit ang teleponong ito.';

  @override
  String get recoverySaved =>
      'Naitago ko na ang recovery key sa ligtas na lugar';

  @override
  String get typeBackLabel => 'I-type ang huling 6 na karakter ng key';

  @override
  String get typeBackHelper => 'Tinitiyak nito na tama ang pagkakopya mo.';

  @override
  String get typeBackMismatch => 'Hindi ito tugma sa key sa itaas.';

  @override
  String get finishSetup => 'Tapusin ang setup';

  @override
  String get appName => 'Siloed';

  @override
  String get lockedLine => 'Naka-lock. Ligtas ang mga dokumento mo.';

  @override
  String get unlock => 'Buksan';

  @override
  String get wrongPassword => 'Mali ang password na iyan.';

  @override
  String tooManyTries(int seconds) {
    return 'Masyadong maraming subok. Maghintay ng $seconds segundo.';
  }

  @override
  String get showHint => 'Ipakita ang pahiwatig';

  @override
  String get noHint => 'Walang inilagay na pahiwatig';

  @override
  String get hintWarningLock =>
      'Makikita ng sinumang may hawak ng telepono ang pahiwatig na ito.';

  @override
  String get forgotPassword => 'Nakalimutan? Gamitin ang recovery key';

  @override
  String get forgotTitle => 'Buksan gamit ang recovery key';

  @override
  String get forgotBody =>
      'I-type ang recovery key na na-print o isinulat mo noong ini-setup mo ang app.';

  @override
  String get recoveryKeyLabel => 'Recovery key';

  @override
  String get recoveryKeyHelper =>
      'Malalaki o maliliit na letra, may gitling man o wala.';

  @override
  String get openWithKey => 'Buksan ang mga dokumento';

  @override
  String get wrongRecoveryKey => 'Mali ang recovery key na iyan.';

  @override
  String get malformedRecoveryKey =>
      'Ang recovery key ay may 26 na letra at numero.';

  @override
  String get useFingerprint => 'Gamitin ang fingerprint';

  @override
  String get newPasswordTitle => 'Pumili ng bagong master password';

  @override
  String get saveNewPassword => 'I-save ang bagong password';

  @override
  String get somethingWrong => 'May nangyaring mali. Pakisubukan ulit.';

  @override
  String get documentsTitle => 'Mga Dokumento';

  @override
  String get lock => 'I-lock';

  @override
  String get touchSensor => 'Idikit ang daliri sa sensor ng telepono';

  @override
  String get or => 'o';

  @override
  String get fingerprintUnlock => 'Buksan gamit ang fingerprint';

  @override
  String get fingerprintPromptTitle => 'Buksan ang Siloed';

  @override
  String get fingerprintPromptCancel => 'Gamitin ang password';

  @override
  String get fingerprintChanged =>
      'Pinatay ang pagbukas gamit ang fingerprint dahil nagbago ang mga fingerprint sa teleponong ito. Gamitin ang password mo, saka ito i-on muli sa Settings.';

  @override
  String get fingerprintConfirmTitle =>
      'I-type ang master password mo para i-on ang pagbukas gamit ang fingerprint';

  @override
  String get fingerprintNotSetUp =>
      'Magdagdag muna ng fingerprint sa settings ng telepono.';

  @override
  String get turnOn => 'I-on';

  @override
  String get cancel => 'Kanselahin';

  @override
  String get addDocument => 'Magdagdag ng dokumento';

  @override
  String get chooseFromPhone => 'Pumili mula sa telepono';

  @override
  String importChoiceIntro(int count) {
    return 'Pumili ka ng $count larawan. Pagsamahin ba bilang mga pahina ng isang dokumento, o i-save ang bawat isa bilang sariling dokumento?';
  }

  @override
  String get importConfirmOne =>
      'Sigurado ka bang gusto mong idagdag ang dokumentong ito sa Siloed?';

  @override
  String importConfirmMany(int count) {
    return 'Sigurado ka bang gusto mong idagdag ang $count dokumentong ito sa Siloed?';
  }

  @override
  String get importAddOne => 'Idagdag ang dokumento';

  @override
  String importAddMany(int count) {
    return 'Idagdag ang $count dokumento';
  }

  @override
  String get importOneDocument => 'Isang dokumento';

  @override
  String get importSeparate => 'Magkakahiwalay na dokumento';

  @override
  String importSavingProgress(int current, int total) {
    return 'Isine-save ang $current sa $total';
  }

  @override
  String get importSavingAll => 'Isine-save ang mga larawan mo…';

  @override
  String get importDoneTitle => 'Na-save na';

  @override
  String importDoneCount(int count) {
    return 'Na-save ang $count dokumento.';
  }

  @override
  String get importGalleryReminder =>
      'Naka-save na ang mga larawan mo sa app na ito. Nasa gallery ng telepono o sa Google Photos pa rin ang mga kopya hanggang burahin mo ang mga ito.';

  @override
  String importSkippedTooBig(int count) {
    return 'Lampas 100 MB ang $count file kaya nilaktawan.';
  }

  @override
  String get importTooBig =>
      'Masyadong malaki ang file na ito. Hanggang 100 MB lang.';

  @override
  String importPartial(int saved, int total) {
    return '$saved sa $total ang na-save. Hindi na-save ang iba. Pakisubukan ulit.';
  }

  @override
  String get importFailed =>
      'Hindi na-save. Walang naidagdag. Pakisubukan ulit.';

  @override
  String get importDone => 'Tapos na';

  @override
  String pageXofY(int x, int y) {
    return 'Pahina $x sa $y';
  }

  @override
  String get checkCorners => 'Suriin ang mga sulok';

  @override
  String get checkCornersBody =>
      'I-drag ang mga bilog papunta sa mga sulok ng papel.';

  @override
  String get findCorners => 'Hanapin ang mga sulok';

  @override
  String get findCornersBody =>
      'Hindi namin nakita ang gilid. I-drag ang mga bilog papunta sa mga sulok ng papel.';

  @override
  String get moveCornerTL => 'Ilipat ang kaliwang itaas na sulok';

  @override
  String get moveCornerTR => 'Ilipat ang kanang itaas na sulok';

  @override
  String get moveCornerBR => 'Ilipat ang kanang ibabang sulok';

  @override
  String get moveCornerBL => 'Ilipat ang kaliwang ibabang sulok';

  @override
  String pageN(int n) {
    return 'Pahina $n';
  }

  @override
  String get addPage => 'Magdagdag';

  @override
  String get useWholePhoto => 'Gamitin ang buong litrato';

  @override
  String get rotate => 'Paikutin';

  @override
  String get rotateLabel => 'Paikutin pakanan ang pahina';

  @override
  String get retake => 'Kunan ulit';

  @override
  String get saveDocument => 'I-save ang dokumento';

  @override
  String get takePhoto => 'Kumuha ng litrato';

  @override
  String get cameraNotAllowedTitle => 'Hindi pinapayagan ang camera';

  @override
  String get cameraNotAllowedBody =>
      'Para makakuha ng litrato ng mga papel mo, kailangang magamit ng app na ito ang camera. Buksan ang settings, piliin ang Permissions, at payagan ang Camera. Nananatili sa teleponong ito ang mga litrato.';

  @override
  String get openSettings => 'Buksan ang settings';

  @override
  String get cameraError =>
      'Hindi nabuksan ang camera. Pakisara ito at subukan ulit.';

  @override
  String get photoUnreadable =>
      'Hindi mabasa ang litratong ito. Pakikuha ulit.';

  @override
  String discardPhotosTitle(int count) {
    return 'Itatapon ba ang mga litrato?';
  }

  @override
  String get discardPhotosBody => 'Wala pang na-save.';

  @override
  String get keepPhotos => 'Itago ang mga litrato';

  @override
  String get throwAway => 'Itapon';

  @override
  String get saveCorners => 'I-save ang mga sulok';

  @override
  String get notSavedLocked =>
      'Nag-lock ang app kaya walang na-save. Pakibuksan at subukan ulit.';

  @override
  String get couldNotProcessPage =>
      'Hindi nagawa ang nilinis na kopya ng pahinang ito. Ligtas ang orihinal na litrato mo.';

  @override
  String get documentGone => 'Wala na ang dokumentong ito.';

  @override
  String get settings => 'Settings';

  @override
  String get searchHint => 'Maghanap ng salita';

  @override
  String get filters => 'Salain';

  @override
  String filtersCount(int count) {
    return 'Salain · $count';
  }

  @override
  String removeFilter(String name) {
    return 'Alisin ang $name';
  }

  @override
  String docCount(int count) {
    return '$count dokumento';
  }

  @override
  String pageCount(int count) {
    return '$count pahina';
  }

  @override
  String get byDateOnDoc => 'ayon sa petsa sa dokumento';

  @override
  String get byDateAdded => 'ayon sa petsa ng pagdagdag';

  @override
  String readingDocs(int count) {
    return 'Binabasa ang mga dokumento… ($count pa)';
  }

  @override
  String get needsChecking => 'Kailangang suriin';

  @override
  String get emptyTitle => 'Wala pang dokumento';

  @override
  String get emptyBody =>
      'Kunan ng litrato ang resibo o pumili mula sa telepono mo.';

  @override
  String get nothingMatches => 'Walang tugma';

  @override
  String get clearFilters => 'Alisin ang mga salain';

  @override
  String get clearAll => 'Alisin lahat';

  @override
  String get year => 'Taon';

  @override
  String monthIn(int year) {
    return 'Buwan sa $year';
  }

  @override
  String get allMonths => 'Lahat ng buwan';

  @override
  String get whereFrom => 'Pinanggalingan';

  @override
  String showAllPlaces(int count) {
    return 'Ipakita lahat ng $count pinanggalingan';
  }

  @override
  String showNDocs(int count) {
    return 'Ipakita ang $count dokumento';
  }

  @override
  String get noDocsMatch => 'Walang tugmang dokumento';

  @override
  String get unnamedSource => 'Wala pang pangalan';

  @override
  String get placeholderPdf => 'PDF file';

  @override
  String get placeholderFile => 'File';

  @override
  String get placeholderPreparing => 'Inihahanda…';

  @override
  String get placeholderNoPreview => 'Walang preview';

  @override
  String get categoryReceipt => 'Resibo';

  @override
  String get categoryBill => 'Bayarin';

  @override
  String get categoryId => 'ID';

  @override
  String get categoryWarranty => 'Warranty';

  @override
  String get categorySchool => 'Paaralan';

  @override
  String get categoryOther => 'Iba pa';

  @override
  String get cleanedCopy => 'Nilinis na kopya';

  @override
  String get originalPhoto => 'Orihinal na litrato';

  @override
  String swipeNext(int x, int y) {
    return 'Pahina $x sa $y · i-swipe para sa susunod';
  }

  @override
  String get onePage => '1 pahina';

  @override
  String dateSuggest(String raw) {
    return 'Nakasulat sa papel: $raw. Ito ba ang petsa?';
  }

  @override
  String useDate(String date) {
    return 'Gamitin ang $date';
  }

  @override
  String get pickAnotherDate => 'Pumili ng ibang petsa';

  @override
  String get from => 'Mula sa';

  @override
  String get dateOnDoc => 'Petsa sa dokumento';

  @override
  String get notSetYet => 'Wala pa';

  @override
  String get total => 'Kabuuan';

  @override
  String get kind => 'Uri';

  @override
  String get addedToApp => 'Idinagdag sa app';

  @override
  String get addDetails => 'Lagyan ng detalye';

  @override
  String get detailsIntroOne =>
      'Naka-save na ang dokumento mo. Ilagay ang alam mo ngayon, o laktawan muna ito at gawin mamaya.';

  @override
  String detailsIntroMany(int count) {
    return 'Naka-save na ang $count dokumento. Ang ilalagay mo rito ay para sa lahat ng mga ito. Puwede mo ring laktawan muna ito at gawin mamaya.';
  }

  @override
  String get editDetails => 'Baguhin ang mga detalye';

  @override
  String get skipForNow => 'Laktawan muna';

  @override
  String get pickDate => 'Pumili ng petsa';

  @override
  String get detailsReading =>
      'Binabasa pa ang papel. Lalabas dito ang petsang makikita rito.';

  @override
  String get detailsNotSaved =>
      'Hindi na-save ang mga detalye. Pakisubukan ulit.';

  @override
  String get wordsFound => 'Mga salitang nabasa rito';

  @override
  String get copy => 'Kopyahin';

  @override
  String get showAll => 'Ipakita lahat';

  @override
  String get stillReading => 'Binabasa pa ang dokumentong ito…';

  @override
  String get moveToTrash => 'Ilipat sa basurahan';

  @override
  String get trashConfirmTitle => 'Ilipat sa basurahan?';

  @override
  String get trashConfirmBody =>
      'Maibabalik mo ito mula sa Basurahan sa Settings.';

  @override
  String get dateTwoReadings =>
      'Puwede itong basahin sa dalawang paraan. Alin ang tama?';

  @override
  String get dateSuggestNoText =>
      'May petsang nabasa sa papel. Ito ba ang petsa?';

  @override
  String get save => 'I-save';

  @override
  String get usedBefore => 'Nagamit na dati';

  @override
  String get totalHelper => 'Numero lang, halimbawa 1450.00';

  @override
  String get noWordsFound => 'Walang salitang nabasa rito.';

  @override
  String get copiedNote =>
      'Nakopya. Aalisin ito sa clipboard pagkalipas ng 1 minuto.';

  @override
  String get adjustCorners => 'Ayusin ang mga sulok';

  @override
  String get close => 'Isara';

  @override
  String get openFullScreen => 'Buksan nang buong screen';

  @override
  String get pdfUnreadable => 'Hindi maipakita ang PDF na ito.';

  @override
  String get changePages => 'Baguhin ang mga pahina';

  @override
  String get trash => 'Basurahan';

  @override
  String get pagesTitle => 'Mga pahina';

  @override
  String get moveUp => 'Ilipat pataas';

  @override
  String get moveDown => 'Ilipat pababa';

  @override
  String get removePage => 'Alisin ang pahina';

  @override
  String removePageTitle(int n) {
    return 'Alisin ang pahina $n?';
  }

  @override
  String get removePageBody =>
      'Mabubura sa app ang litrato nito at ang nilinis na kopya. Hindi na ito maibabalik.';

  @override
  String get addPagesOnlyPhotos =>
      'Litrato lang ang puwedeng idagdag bilang pahina. Walang naidagdag.';

  @override
  String pagesAdded(int count) {
    return 'Naidagdag ang $count pahina.';
  }

  @override
  String get trashNote =>
      'Binubura ang mga dokumento sa basurahan pagkalipas ng 30 araw.';

  @override
  String get trashEmpty => 'Walang laman ang basurahan';

  @override
  String daysLeft(int count) {
    return '$count araw pa';
  }

  @override
  String get trashDueNow => 'Buburahin sa susunod na pagbukas ng app';

  @override
  String get bringBack => 'Ibalik';

  @override
  String get deleteForever => 'Burahin nang tuluyan';

  @override
  String get deleteForeverTitle => 'Burahin nang tuluyan?';

  @override
  String get deleteForeverBody =>
      'Tuluyan itong mabubura sa teleponong ito. Wala nang makakapagbalik nito.';

  @override
  String get broughtBack => 'Nasa Mga Dokumento na ulit ito.';

  @override
  String get printKey => 'I-print ang key';

  @override
  String get print => 'I-print';

  @override
  String get shareCopy => 'Magbahagi ng kopya';

  @override
  String get shareTitle => 'Ibahagi ang kopyang walang lock?';

  @override
  String get shareBody =>
      'Lalabas ang kopya sa app. Mababasa ito ng sinumang makatanggap, at hindi na ito mababawi ng app.';

  @override
  String get whichCopy => 'Aling kopya?';

  @override
  String cleanedCopyPages(int count) {
    return 'Nilinis na kopya, $count pahina';
  }

  @override
  String get originalPhotos => 'Mga orihinal na litrato';

  @override
  String get shareCopyBtn => 'Ibahagi ang kopya';

  @override
  String get saveCopyBtn => 'I-save sa telepono o USB';

  @override
  String copySavedCount(int count) {
    return 'Na-save ang $count file sa telepono mo.';
  }

  @override
  String get printTitle => 'I-print ang dokumentong ito';

  @override
  String get cleanedCopyInk => '(mas malinaw, mas tipid sa tinta)';

  @override
  String get whichPages => 'Aling mga pahina?';

  @override
  String get pagesBoth => 'Pareho';

  @override
  String get pagesAll => 'Lahat';

  @override
  String get choosePages => 'Pumili ng pahina…';

  @override
  String get printNote =>
      'Susunod, bubukas ang print screen ng telepono. Doon piliin ang printer mo. Kung \"Save as PDF\" ang pipiliin mo, walang lock ang file na iyon.';

  @override
  String get usbPrinterNote =>
      'Nakakabit ba ang printer sa computer gamit ang kable, gaya ng Canon E410? Hindi ito maaabot ng telepono.';

  @override
  String get sendToComputer => 'Magpadala na lang ng kopya sa computer';

  @override
  String get continueToPrint => 'Magpatuloy sa pag-print';

  @override
  String get backup => 'Backup';

  @override
  String get backupBody =>
      'Isang naka-lock na file na may lahat ng dokumento. Itago ito sa USB drive o sa ibang computer. Mabubuksan lang ito gamit ang master password mo.';

  @override
  String get lastBackupNever => 'Huling backup: wala pa';

  @override
  String lastBackupOn(String date) {
    return 'Huling backup: $date';
  }

  @override
  String get makeBackup => 'Mag-backup ngayon';

  @override
  String get restoreBackup => 'Ibalik mula sa backup';

  @override
  String get backupTitle => 'I-backup ang mga dokumento mo';

  @override
  String get backupSaveToFiles => 'I-save sa telepono o USB';

  @override
  String get backupShareFile => 'Ibahagi ang backup file';

  @override
  String get backupWorking => 'Gumagawa ng backup…';

  @override
  String get backupSaved =>
      'Na-save na ang backup. Itago ang file na ito sa ligtas na lugar, malayo sa teleponong ito.';

  @override
  String get backupCancelled => 'Walang na-save na backup.';

  @override
  String get backupFailed => 'Hindi nakagawa ng backup. Pakisubukan ulit.';

  @override
  String get backupReminderTitle => 'Oras na para mag-backup';

  @override
  String get backupReminderNever =>
      'Wala ka pang backup. Mag-save ng naka-lock na kopya sakaling mawala ang teleponong ito.';

  @override
  String get backupReminderOverdue =>
      'Mahigit 30 araw na mula noong huli mong backup.';

  @override
  String get backupNow => 'Mag-backup ngayon';

  @override
  String get backupLater => 'Mamaya na';

  @override
  String get restoreTitle => 'Ibalik mula sa backup';

  @override
  String get restoreIntro =>
      'Pumili ng .siloed backup file, saka i-type ang master password o recovery key mula sa backup na iyon.';

  @override
  String get restorePickFile => 'Pumili ng backup file';

  @override
  String get restoreChangeFile => 'Pumili ng ibang file';

  @override
  String restorePickedFile(String name) {
    return 'File: $name';
  }

  @override
  String get restoreSecretLabel => 'Master password o recovery key';

  @override
  String get restoreSecretHelper =>
      'Gamitin ang password o recovery key na nag-lock sa backup na ito.';

  @override
  String get restoreAction => 'Ibalik ang mga dokumento';

  @override
  String get restoreWorking => 'Ibinabalik ang mga dokumento…';

  @override
  String get restoreWrongSecret =>
      'Hindi mabuksan ang backup na ito gamit ang password o recovery key na iyan.';

  @override
  String get restoreCorrupt =>
      'Sira ang file na ito o hindi ito Siloed backup.';

  @override
  String get restoreReplaceTitle => 'Palitan ang mga kasalukuyang dokumento?';

  @override
  String get restoreReplaceBody =>
      'Papalitan ng backup ang lahat ng dokumentong nasa teleponong ito ngayon. Mawawala ang mga dokumentong idinagdag pagkatapos ng backup na iyon.';

  @override
  String get restoreReplaceConfirm => 'Palitan at ibalik';

  @override
  String get languageHeading => 'Language · Wika';

  @override
  String get sortHeading => 'Ipakita at ayusin ang mga dokumento ayon sa';

  @override
  String get sortDateOnDoc => 'Petsa sa dokumento';

  @override
  String get sortDateOnDocHelp =>
      'Kung walang petsa ang papel, ang araw ng pagdagdag ang gagamitin.';

  @override
  String get sortDateAdded => 'Petsa ng pagdagdag sa app';

  @override
  String get security => 'Seguridad';

  @override
  String get lockAfter => 'I-lock kapag hindi ginamit nang';

  @override
  String get autoLock30s => '30 segundo';

  @override
  String get autoLock1m => '1 minuto';

  @override
  String get autoLock3m => '3 minuto';

  @override
  String get autoLock5m => '5 minuto';

  @override
  String autoLockCustomSeconds(int seconds) {
    return '$seconds segundo';
  }

  @override
  String get changePassword => 'Palitan ang master password';

  @override
  String get currentPassword => 'Kasalukuyang master password';

  @override
  String get passwordChanged => 'Napalitan na ang master password.';

  @override
  String get printNewKey => 'Mag-print ng bagong recovery key';

  @override
  String get newKeyIntro =>
      'I-type ang master password mo para gumawa ng bagong recovery key. Kapag nakumpirma mo na ang bagong key, hindi na gagana ang luma.';

  @override
  String get recoveryKeyUpdated => 'Na-save na ang bagong recovery key.';

  @override
  String get lockedAutoIdle =>
      'Kusang nag-lock ang Siloed dahil hindi ito nagamit para manatiling ligtas ang mga dokumento mo.';

  @override
  String get lockConfirmTitle => 'I-lock ang Siloed?';

  @override
  String get lockConfirmBody =>
      'Kakailanganin mo ang master password mo para mabuksan ulit ang mga dokumento mo.';

  @override
  String get documentKinds => 'Mga uri ng dokumento';

  @override
  String kindCount(int count) {
    return '$count uri';
  }

  @override
  String get addKind => 'Magdagdag ng uri';

  @override
  String get renameKind => 'Palitan ang pangalan';

  @override
  String get renameKindTitle => 'Palitan ang pangalan ng uri';

  @override
  String get deleteKind => 'Burahin';

  @override
  String deleteKindTitle(String name) {
    return 'Burahin ang \"$name\"?';
  }

  @override
  String get deleteKindBody =>
      'Walang dokumentong gumagamit ng uring ito ngayon.';

  @override
  String get kindNameLabel => 'Pangalan ng uri';

  @override
  String get kindNameEmpty => 'Maglagay ng pangalan.';

  @override
  String get kindNameDuplicate => 'May ganyang uri na.';

  @override
  String kindInUse(int count) {
    return 'Ginagamit sa $count dokumento';
  }

  @override
  String get kindUnused => 'Hindi ginagamit sa kahit anong dokumento';

  @override
  String get textSizeHeading => 'Laki ng teksto';

  @override
  String get textSizeNormal => 'Normal';

  @override
  String get textSizeLarge => 'Malaki';

  @override
  String get textSizeHelper =>
      'Karaniwan ay 1.0×. Mas malaki ang mga salita sa Malaki (1.3×).';

  @override
  String get sharedPdfWaiting =>
      'May ibinahaging PDF na naghihintay. I-unlock para ma-import ito.';

  @override
  String get sharedOnlyPdf =>
      'PDF lang ang maaaring i-import sa paraang ito. Walang naidagdag.';

  @override
  String get sharedUnreadable =>
      'Hindi mabasa ang ibinahaging file. Pakisubukan muli.';

  @override
  String get sharedSetupFirst =>
      'Tapusin muna ang pag-set up ng Siloed, pagkatapos ay ibahagi muli ang PDF.';

  @override
  String get detailsPrefilledNote =>
      'May mga detalyeng napunan mula sa ibinahaging file. Suriin muna bago i-save.';

  @override
  String get selectDocs => 'Pumili';

  @override
  String selectedCount(int count) {
    return '$count napili';
  }

  @override
  String get selectAll => 'Piliin lahat';

  @override
  String get clearSelection => 'Alisin';

  @override
  String moveToTrashCount(int count) {
    return 'Ilipat sa basurahan ($count)';
  }

  @override
  String trashManyConfirmTitle(int count) {
    return 'Ilipat sa basurahan ang $count dokumento?';
  }

  @override
  String movedToTrashCount(int count) {
    return 'Inilipat sa basurahan ang $count dokumento.';
  }
}
