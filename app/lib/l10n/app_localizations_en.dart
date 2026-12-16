// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class LEn extends L {
  LEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Cartarium';

  @override
  String get ok => 'OK';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get retry => 'Try again';

  @override
  String get close => 'Close';

  @override
  String get add => 'Add';

  @override
  String get edit => 'Edit';

  @override
  String get saved => 'Saved';

  @override
  String get loading => 'Loading …';

  @override
  String get errorNetwork =>
      'Server unreachable. Check the address and your connection.';

  @override
  String errorGeneric(String code) {
    return 'Something went wrong ($code).';
  }

  @override
  String get err_invalid_credentials => 'Wrong username or password.';

  @override
  String get err_too_many_attempts =>
      'Too many failed attempts. Please wait 15 minutes.';

  @override
  String get err_unauthorized => 'Please sign in again.';

  @override
  String get err_forbidden => 'You don\'t have permission for this.';

  @override
  String get err_already_exists => 'That already exists.';

  @override
  String get err_already_set_up => 'The server is already set up.';

  @override
  String get err_password_too_short =>
      'The password is too short (at least 8 characters).';

  @override
  String get err_password_too_long => 'The password is too long.';

  @override
  String get err_wrong_password => 'The current password is wrong.';

  @override
  String get err_invalid_username => 'Invalid username.';

  @override
  String get err_path_not_found => 'Folder not found.';

  @override
  String get err_paths_required => 'Please enter at least one folder.';

  @override
  String get err_name_required => 'Please enter a name.';

  @override
  String get err_cannot_delete_self => 'You can\'t delete yourself.';

  @override
  String get err_cannot_demote_self =>
      'You can\'t remove your own admin rights.';

  @override
  String get err_provider_unavailable =>
      'The metadata source is unavailable right now.';

  @override
  String get err_write_failed =>
      'Writing to the file failed. The original is unchanged.';

  @override
  String get err_unsupported_file => 'This format is not supported.';

  @override
  String get err_email_not_configured => 'E-mail is not set up on the server.';

  @override
  String get err_oidc_failed => 'Sign-in via the identity provider failed.';

  @override
  String get err_book_not_found => 'Book not found.';

  @override
  String get serverAddress => 'Server address';

  @override
  String get serverAddressHint => 'e.g. http://192.168.178.30:6060';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get stayLoggedIn => 'Stay signed in';

  @override
  String get login => 'Sign in';

  @override
  String get loginWelcome => 'Welcome back to your archive';

  @override
  String get or => 'or';

  @override
  String loginWith(String provider) {
    return 'Sign in with $provider';
  }

  @override
  String get setupTitle => 'Set up the server';

  @override
  String get setupIntro =>
      'Create the first account. It gets full admin rights.';

  @override
  String get setupCreate => 'Create account';

  @override
  String get displayName => 'Display name';

  @override
  String get passwordRepeat => 'Repeat password';

  @override
  String get passwordsDiffer => 'The passwords don\'t match.';

  @override
  String get fieldRequired => 'Required';

  @override
  String get connect => 'Connect';

  @override
  String get changeServer => 'Change server';

  @override
  String get navHome => 'Home';

  @override
  String get navLibrary => 'Library';

  @override
  String get navAudiobooks => 'Audiobooks';

  @override
  String get navShelves => 'Shelves';

  @override
  String get navSearch => 'Search';

  @override
  String get navAdmin => 'Administration';

  @override
  String get navSettings => 'Settings';

  @override
  String get navUsers => 'Users';

  @override
  String get navProfile => 'Profile';

  @override
  String get mainNavigation => 'Main navigation';

  @override
  String get continueReading => 'Continue reading';

  @override
  String get newInArchive => 'New in the archive';

  @override
  String get yourShelves => 'Your shelves';

  @override
  String get emptyLibrary =>
      'No books yet. Add a library under Administration.';

  @override
  String get emptyLibraryUser => 'No books visible yet.';

  @override
  String get showAll => 'Show all';

  @override
  String get filterAll => 'All';

  @override
  String get kindEbook => 'E-books';

  @override
  String get kindComic => 'Comics';

  @override
  String get kindAudiobook => 'Audiobooks';

  @override
  String get sortBy => 'Sort';

  @override
  String get sortTitle => 'Title';

  @override
  String get sortAdded => 'Recently added';

  @override
  String get sortSeries => 'Series';

  @override
  String get searchHint => 'Search title, author, series …';

  @override
  String get noResults => 'No results.';

  @override
  String get gridView => 'Grid view';

  @override
  String get listView => 'List view';

  @override
  String percentDone(Object percent) {
    return '$percent %';
  }

  @override
  String get read => 'Read';

  @override
  String get listen => 'Listen';

  @override
  String continueAt(Object percent) {
    return 'Continue · $percent %';
  }

  @override
  String get download => 'Download';

  @override
  String get sendToReader => 'Send to e-reader';

  @override
  String get addToShelf => 'Add to shelf';

  @override
  String get removeFromShelf => 'Remove from shelf';

  @override
  String get tabOverview => 'Overview';

  @override
  String get tabMetadata => 'Metadata';

  @override
  String get tabFiles => 'Files';

  @override
  String get format => 'Format';

  @override
  String get language => 'Language';

  @override
  String get published => 'Published';

  @override
  String get series => 'Series';

  @override
  String get seriesIndex => 'Volume';

  @override
  String get isbn => 'ISBN';

  @override
  String get title => 'Title';

  @override
  String get authors => 'Authors';

  @override
  String get authorsHint => 'Separate several with commas';

  @override
  String get narrators => 'Narrators';

  @override
  String get description => 'Description';

  @override
  String get searchMetadata => 'Search metadata';

  @override
  String get writeToFile => 'Write to file';

  @override
  String get writeToFileHint =>
      'Writes to a copy first, checks it and only then replaces the file.';

  @override
  String get writtenToFile => 'Written to the file.';

  @override
  String get lockedHint => 'Edited by hand · protected during scans';

  @override
  String get markRead => 'Mark as read';

  @override
  String get markUnread => 'Mark as unread';

  @override
  String pageCount(int count) {
    return '$count pages';
  }

  @override
  String get duration => 'Duration';

  @override
  String get size => 'Size';

  @override
  String get added => 'Added';

  @override
  String metadataResults(String provider) {
    return 'Results from $provider';
  }

  @override
  String get applyResult => 'Apply';

  @override
  String get sent => 'Sent.';

  @override
  String get recipient => 'Recipient (e-mail)';

  @override
  String get shelves => 'Shelves';

  @override
  String get newShelf => 'New shelf';

  @override
  String get shelfName => 'Shelf name';

  @override
  String get smartShelf => 'Smart shelf';

  @override
  String bookCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books',
      one: '1 book',
      zero: 'No books',
    );
    return '$_temp0';
  }

  @override
  String get noShelves => 'No shelves yet.';

  @override
  String deleteShelfConfirm(String name) {
    return 'Delete shelf “$name”? The books are kept.';
  }

  @override
  String missingTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books no longer present',
      one: '1 book no longer present',
    );
    return '$_temp0';
  }

  @override
  String get missingBody =>
      'The files were not found during the last scan. Reading progress, shelves and metadata are kept until you decide. If a file reappears, the book comes back automatically.';

  @override
  String get ignore => 'Ignore';

  @override
  String get deleteAll => 'Delete all';

  @override
  String get showList => 'Show list';

  @override
  String get hideList => 'Hide list';

  @override
  String deleteMissingConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Permanently delete $count entries?',
      one: 'Permanently delete 1 entry?',
    );
    return '$_temp0 Reading progress and notes for them are lost. The files themselves are not affected.';
  }

  @override
  String get libraries => 'Libraries';

  @override
  String get addLibrary => 'Add library';

  @override
  String get libraryName => 'Name';

  @override
  String get libraryPaths => 'Folders on the server';

  @override
  String get libraryPathsHint => 'One folder per line, e.g. /books';

  @override
  String get folder => 'Folder';

  @override
  String get books => 'Books';

  @override
  String get status => 'Status';

  @override
  String get scanNow => 'Rescan';

  @override
  String get scanning => 'Scanning';

  @override
  String get ready => 'Ready';

  @override
  String deleteLibraryConfirm(String name) {
    return 'Remove library “$name”? The files are kept.';
  }

  @override
  String get users => 'Users';

  @override
  String get addUser => 'Add user';

  @override
  String get isAdmin => 'Admin';

  @override
  String get canUpload => 'Can upload';

  @override
  String get canEdit => 'Can edit metadata';

  @override
  String get libraryAccess => 'Visible libraries';

  @override
  String deleteUserConfirm(String name) {
    return 'Delete user “$name”?';
  }

  @override
  String get server => 'Server';

  @override
  String libraryStats(int authors, int books, int series) {
    return '$books books · $authors authors · $series series';
  }

  @override
  String get appearance => 'Appearance';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeOled => 'OLED';

  @override
  String get languageSetting => 'Language';

  @override
  String get languageSystem => 'Device language';

  @override
  String get changePassword => 'Change password';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get devicePassword => 'Device password';

  @override
  String get devicePasswordHint =>
      'For OPDS apps and KOReader. Separate from your sign-in password so that never sits on the e-reader.';

  @override
  String get devicePasswordSet => 'Set up';

  @override
  String get devicePasswordNotSet => 'Not set up';

  @override
  String get setDevicePassword => 'Set device password';

  @override
  String get removeDevicePassword => 'Remove device password';

  @override
  String get logout => 'Sign out';

  @override
  String appVersion(String version) {
    return 'Cartarium $version';
  }

  @override
  String serverVersion(String version) {
    return 'Server $version';
  }

  @override
  String get licenses => 'Licenses';

  @override
  String get admin => 'Admin';

  @override
  String get user => 'User';

  @override
  String get pages => 'Pages';

  @override
  String get addSession => 'Add reading session';

  @override
  String get sessionMinutes => 'Duration in minutes';

  @override
  String get uploadNewVersion => 'Upload new version';

  @override
  String get uploadNewVersionHint =>
      'Replaces the file. Reading progress, shelves and edited metadata are kept.';

  @override
  String get tags => 'Genres';

  @override
  String get mainSeries => 'Main series';

  @override
  String get addSeries => 'Add series';

  @override
  String get newCoverSelected => 'New cover will be applied';

  @override
  String get usersHint => 'Accounts, permissions, visible libraries';

  @override
  String get duplicates => 'Duplicate books';

  @override
  String get duplicatesHint => 'Same ISBN or same title and author';

  @override
  String get noDuplicates => 'No duplicates found.';

  @override
  String get duplicateIsbn => 'Same ISBN';

  @override
  String get duplicateTitle => 'Same title and author';

  @override
  String get serverSettings => 'Server settings';

  @override
  String get serverSettingsHint => 'Inbox, naming, e-mail, identity provider';

  @override
  String get settingPublicUrl => 'Public address (for OIDC)';

  @override
  String get settingInbox => 'Inbox folder';

  @override
  String get settingNaming => 'Naming pattern';

  @override
  String get settingSmtpUser => 'SMTP user';

  @override
  String get settingSmtpPassword => 'SMTP password';

  @override
  String get settingSmtpFrom => 'Sender';

  @override
  String get settingOidcLabel => 'Sign-in button label';

  @override
  String get passwordKeepHint => 'Leave empty to keep it';

  @override
  String get homeLibraries => 'On the home page';

  @override
  String get security => 'Security';

  @override
  String get peek => 'Peek inside';

  @override
  String get peekHint => 'Progress is not saved';

  @override
  String get contents => 'Contents';

  @override
  String get textSmaller => 'Smaller text';

  @override
  String get textLarger => 'Larger text';

  @override
  String get readerNoFile => 'This book has no readable file.';

  @override
  String get readerFailed => 'The book could not be opened.';

  @override
  String track(int n) {
    return 'Part $n';
  }

  @override
  String get tracks => 'Parts';

  @override
  String get speed => 'Speed';

  @override
  String get sleepTimer => 'Sleep timer';

  @override
  String sleepMinutes(int n) {
    return '$n min';
  }

  @override
  String get sleepEndOfTrack => 'End of part';

  @override
  String get sleepOff => 'Timer off';

  @override
  String get sleepStopped => 'The sleep timer paused playback.';

  @override
  String get back30 => 'Back 30 seconds';

  @override
  String get forward30 => 'Forward 30 seconds';

  @override
  String get previousTrack => 'Previous part';

  @override
  String get nextTrack => 'Next part';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get playerFailed => 'The audiobook could not be played.';

  @override
  String get saveOffline => 'Save offline';

  @override
  String get savedOffline => 'Saved offline';

  @override
  String removeOfflineQuestion(String title) {
    return 'Remove the offline copy of “$title”?';
  }

  @override
  String get remove => 'Remove';

  @override
  String get offlineBooks => 'Books saved offline';

  @override
  String get offlineTitle => 'Offline';

  @override
  String get offlineBanner =>
      'The server can\'t be reached. You are seeing your books saved offline; reading progress is sent at the next contact.';

  @override
  String get reconnect => 'Reconnect';

  @override
  String get offlineEmpty =>
      'No books saved offline yet. Choose “Save offline” on a book\'s page.';

  @override
  String offlineSize(int count, String size) {
    return '$count books · $size on this device';
  }

  @override
  String logoutOffline(int count) {
    return 'Signing out also deletes the $count books saved offline from this device.';
  }

  @override
  String get settingOfflineDays =>
      'Delete offline books after … days without server contact (0 = never)';
}
