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
  String get sleepEndOfTrack => 'End of chapter';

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

  @override
  String get syncAppearance => 'Sync appearance across all devices';

  @override
  String get syncLanguage => 'Sync language across all devices';

  @override
  String get markHeard => 'Mark as listened';

  @override
  String get markUnheard => 'Mark as not listened';

  @override
  String get addListenSession => 'Add listening session';

  @override
  String get sortAuthor => 'Author';

  @override
  String get sortPublished => 'Publication date';

  @override
  String get sortRecent => 'Recently read';

  @override
  String get sortProgress => 'Reading progress';

  @override
  String get sortRating => 'Rating';

  @override
  String get sortLength => 'Length';

  @override
  String get reverseOrder => 'Reverse order';

  @override
  String get navSeries => 'Series';

  @override
  String get navAuthors => 'Authors';

  @override
  String get searchCatalogHint => 'Search names …';

  @override
  String get contentSection => 'Content';

  @override
  String get showComics => 'Show comics';

  @override
  String get showAudiobooks => 'Show audiobooks';

  @override
  String get expandLibraries => 'Show libraries';

  @override
  String get collapseLibraries => 'Hide libraries';

  @override
  String get searchInBook => 'Search in book';

  @override
  String searchHits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches',
      one: '1 match',
      zero: 'No matches',
    );
    return '$_temp0';
  }

  @override
  String get addBookmark => 'Add bookmark';

  @override
  String get removeBookmark => 'Remove bookmark';

  @override
  String get notesAndBookmarks => 'Bookmarks and notes';

  @override
  String get readerSettings => 'Appearance';

  @override
  String get previousPage => 'Previous page';

  @override
  String get nextPage => 'Next page';

  @override
  String get highlight => 'Highlight';

  @override
  String get addNote => 'Note';

  @override
  String get noNotesYet =>
      'No bookmarks or highlights yet. Select text to highlight a passage.';

  @override
  String get bookmarks => 'Bookmarks';

  @override
  String get highlightsAndNotes => 'Highlights and notes';

  @override
  String get note => 'Note';

  @override
  String get pageTurn => 'Page turning';

  @override
  String get pageTurnBoth => 'Tap and swipe';

  @override
  String get pageTurnTap => 'Tap only';

  @override
  String get pageTurnSwipe => 'Swipe only';

  @override
  String get readerTheme => 'Colours';

  @override
  String get themeApp => 'Like app';

  @override
  String get themeSepia => 'Sepia';

  @override
  String get themeGray => 'Grey';

  @override
  String get themeBlack => 'Black';

  @override
  String get layout => 'Layout';

  @override
  String get layoutPages => 'Pages';

  @override
  String get layoutScroll => 'Scrolling';

  @override
  String get fontSizeLabel => 'Font size';

  @override
  String get fontLabel => 'Font';

  @override
  String get fontBook => 'As in book';

  @override
  String get fontSerif => 'Serif';

  @override
  String get fontSans => 'Sans serif';

  @override
  String get lineHeightLabel => 'Line spacing';

  @override
  String get pageWidth => 'Text width';

  @override
  String get widthNarrow => 'Narrow';

  @override
  String get widthMedium => 'Medium';

  @override
  String get widthWide => 'Wide';

  @override
  String get twoColumns => 'Two columns';

  @override
  String get twoColumnsHint => 'On wide screens like an open book';

  @override
  String get justify => 'Justified text';

  @override
  String get hyphenate => 'Hyphenation';

  @override
  String get chapters => 'Chapters';

  @override
  String get bookmarkAdded => 'Bookmark added';

  @override
  String get noBookmarksYet => 'No bookmarks yet.';

  @override
  String get pickFoldersHint =>
      'Tick the folders that should each become a library. Use the arrow to open subfolders.';

  @override
  String get folderUp => 'Up one level';

  @override
  String get openFolder => 'Open folder';

  @override
  String get noSubfolders => 'No subfolders';

  @override
  String newLibraries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new libraries – names:',
      one: '1 new library – name:',
    );
    return '$_temp0';
  }

  @override
  String get enterPath => 'Enter path';

  @override
  String get path => 'Path';

  @override
  String get err_books_root_missing =>
      'The server\'s books folder was not found. Please enter the path by hand.';

  @override
  String get err_path_outside_books =>
      'This folder is outside the books folder.';

  @override
  String get inbox => 'Inbox';

  @override
  String get inboxHint => 'Upload new files, look up metadata and import';

  @override
  String get uploadToInbox => 'Upload files';

  @override
  String get inboxEmpty => 'The inbox is empty.';

  @override
  String get importInto => 'Into which library?';

  @override
  String get importToLibrary => 'Import';

  @override
  String imported(String library) {
    return 'Imported into “$library”';
  }

  @override
  String importAs(String title) {
    return 'Will be imported as: $title';
  }

  @override
  String deleteInboxItem(String path) {
    return 'Permanently delete “$path” from the inbox?';
  }

  @override
  String uploaded(String name) {
    return '“$name” uploaded';
  }

  @override
  String get err_inbox_not_configured =>
      'No inbox folder is set (server settings).';

  @override
  String get err_inbox_item_not_found =>
      'This entry is no longer in the inbox.';

  @override
  String get err_import_failed => 'The file could not be moved.';

  @override
  String get err_upload_failed => 'The upload failed.';

  @override
  String get err_library_not_found => 'The library no longer exists.';

  @override
  String get settingsGeneral => 'General';

  @override
  String get settingsGeneralHint =>
      'Server address and rules for books saved offline.';

  @override
  String get settingsInboxNaming => 'Inbox and naming';

  @override
  String get settingsInboxHint =>
      'Where new files arrive and how they are filed.';

  @override
  String get settingsEmail => 'Email';

  @override
  String get settingsEmailHint =>
      'Cartarium uses this to send books to e-readers.';

  @override
  String get settingsLogin => 'Sign-in service';

  @override
  String get settingsLoginHint =>
      'Sign in via OIDC, e.g. Authentik or Authelia.';

  @override
  String get statusConfigured => 'set up';

  @override
  String get statusOff => 'off';

  @override
  String get statusOpen => 'open';

  @override
  String get unsavedTitle => 'Save changes?';

  @override
  String unsavedText(String section) {
    return 'The changes in “$section” are not saved yet.';
  }

  @override
  String get discard => 'Discard';

  @override
  String get saveAndContinue => 'Save and continue';

  @override
  String get unsavedChanges => 'Unsaved changes';
}
