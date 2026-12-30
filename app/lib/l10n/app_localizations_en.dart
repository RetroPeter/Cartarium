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
  String get aboutCoffee =>
      'If you want to support the project, I\'d be glad of a coffee. Cartarium stays free of charge and free software.';

  @override
  String get aboutLicence =>
      'Free software under the GNU Affero General Public License, version 3 or later.';

  @override
  String get aboutSource => 'Source code';

  @override
  String get aboutReport => 'Report a problem';

  @override
  String get aboutNotesTitle => 'Intended use and notes';

  @override
  String get aboutNote1Title => '1. What Cartarium is for.';

  @override
  String get aboutNote1Text =>
      'Your own library of e-books, comics, audiobooks and audio dramas on your own server – for reading and listening in the app and in the browser.';

  @override
  String get aboutNote2Title => '2. What Cartarium does not do.';

  @override
  String get aboutNote2Text =>
      'It does not get books for you, does not remove copy protection and sends no data to the developer.';

  @override
  String get aboutNote3Title => '3. Your files.';

  @override
  String get aboutNote3Text =>
      'The server writes metadata into book files only on request, through a checked copy. Cartarium is not a replacement for a backup.';

  @override
  String get aboutNote4Title => '4. Operation.';

  @override
  String get aboutNote4Text =>
      'Meant for the home network or access via VPN. Whoever makes the server reachable directly from the internet is responsible for securing and updating it.';

  @override
  String get aboutNote5Title => '5. Back up your data.';

  @override
  String get aboutNote5Text =>
      'Back up the server\'s data folder with the nightly backup and your books regularly on another drive as well.';

  @override
  String get aboutNote6Title => '6. Open source.';

  @override
  String get aboutNote6Text =>
      'Provided free of charge and outside any business activity; the source code is public.';

  @override
  String get aboutNote7Title => '7. Updates.';

  @override
  String get aboutNote7Text =>
      'Bug fixes and security updates where possible. Please always use the latest version.';

  @override
  String get aboutNote8Title => '8. Contact.';

  @override
  String get aboutNote8Text =>
      'Please report bugs and security issues via “Report a problem” on GitHub.';

  @override
  String get privacyTitle => 'Privacy policy';

  @override
  String get zoomFitHeight => 'Page height';

  @override
  String get spreadCover => 'Cover on its own';

  @override
  String get spreadCoverHint => 'As in print; off: pages 1 and 2 side by side';

  @override
  String get rtlLabel => 'Right to left';

  @override
  String get rtlHint => 'Reading direction for manga';

  @override
  String get slideshowInterval => 'Slideshow: seconds per page';

  @override
  String get slideshowStart => 'Start slideshow';

  @override
  String get slideshowStop => 'Stop slideshow';

  @override
  String get columnsLabel => 'Columns on wide screens';

  @override
  String get columnGap => 'Space between columns';

  @override
  String get gapNarrow => 'Narrow';

  @override
  String get gapMedium => 'Medium';

  @override
  String get gapWide => 'Wide';

  @override
  String get copyText => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get bookInfo => 'About this book';

  @override
  String get dragToReorder => 'Drag to reorder';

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
  String get errorApp =>
      'An unexpected error occurred in the app. Please try again.';

  @override
  String get errorAppWeb =>
      'An unexpected error occurred in the app. Details are in the browser console (F12).';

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
  String get err_email_failed =>
      'The mail could not be sent. Check SMTP server, port, user and password.';

  @override
  String get err_email_not_configured => 'E-mail is not set up on the server.';

  @override
  String get err_oidc_failed => 'Sign-in via the identity provider failed.';

  @override
  String get err_book_not_found => 'Book not found.';

  @override
  String get serverAddress => 'Server address';

  @override
  String get serverAddressHint =>
      'e.g. 192.168.178.30:6060 or https://books.example.org';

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
  String get noDuplicates => 'No duplicates found.';

  @override
  String get duplicateIsbn => 'Same ISBN';

  @override
  String get duplicateTitle => 'Same title and author';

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
  String get sendTestMail => 'Send test mail';

  @override
  String get testMailSent => 'Test mail sent. Check your inbox.';

  @override
  String get hideEbooks => 'Hide e-books';

  @override
  String get hideComics => 'Hide comics';

  @override
  String get hideAudiobooks => 'Hide audiobooks';

  @override
  String get hideKindsLast =>
      'One kind always stays visible. PDFs count as e-books.';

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
  String get readerSettings => 'Reading settings';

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

  @override
  String get readingSection => 'Reading';

  @override
  String get readerSettingsHint =>
      'Font, size, colours, page turns – applies to all books';

  @override
  String get bookCache => 'Cache';

  @override
  String bookCacheUsed(String size) {
    return 'Recently read books, used: $size';
  }

  @override
  String get cacheOff => 'Off';

  @override
  String get clearCache => 'Clear cache';

  @override
  String get readerPerBook => 'Only for this book';

  @override
  String get readerPerBookOn => 'This book has its own settings';

  @override
  String get readerPerBookOff => 'The settings for all books apply';

  @override
  String get zoomLabel => 'Zoom (PDF and comics)';

  @override
  String get zoomFitPage => 'Whole page';

  @override
  String get zoomFitWidth => 'Page width';

  @override
  String get spreadLabel => 'Two-page spreads';

  @override
  String get spreadHint => 'Two pages side by side in landscape';

  @override
  String get stripLabel => 'Comics as long strip';

  @override
  String get stripHint => 'All pages below each other, for scrolling (webtoon)';

  @override
  String get ownFonts => 'Own fonts';

  @override
  String get uploadFont => 'Upload font';

  @override
  String get noFonts => 'No own fonts yet. Upload TTF, OTF or WOFF files.';

  @override
  String deleteFontConfirm(String name) {
    return 'Delete font “$name”?';
  }

  @override
  String get err_unsupported_font =>
      'This is not a supported font file (TTF, OTF, WOFF, WOFF2).';

  @override
  String get err_font_not_found => 'This font no longer exists.';

  @override
  String get groupPersonal => 'Personal';

  @override
  String get groupLibrary => 'Library';

  @override
  String get groupServer => 'Server';

  @override
  String get sectionAccount => 'Account';

  @override
  String get sectionAccountHint => 'Password, device password, sign out';

  @override
  String get sectionView => 'View';

  @override
  String get sectionViewHint => 'Appearance, language, content, home page';

  @override
  String get sectionDevice => 'This device';

  @override
  String get sectionDeviceHint => 'Cache and books saved offline';

  @override
  String get sectionLibrariesHint => 'Folders, scanning, new libraries';

  @override
  String get sectionDuplicates => 'Duplicates & missing';

  @override
  String get sectionDuplicatesHint => 'Same books and books without a file';

  @override
  String get sectionMetadata => 'Metadata & naming';

  @override
  String get sectionConnections => 'Connections';

  @override
  String get sectionConnectionsHint => 'Email and sign-in service';

  @override
  String get sectionTasks => 'Tasks & log';

  @override
  String get sectionTasksHint => 'Running scans and who changed what';

  @override
  String get sectionAbout => 'About';

  @override
  String get sectionAboutHint => 'Version and licences';

  @override
  String get deviceWebHint =>
      'In the browser Cartarium does not store books on the device. Cache and offline books are available in the app.';

  @override
  String get runningTasks => 'Running tasks';

  @override
  String get noRunningTasks => 'Nothing is running';

  @override
  String scanningLibraries(String names) {
    return 'Scanning: $names';
  }

  @override
  String get auditLog => 'Log';

  @override
  String get auditEmpty => 'No entries yet';

  @override
  String get loadMore => 'Load more';

  @override
  String get auditBookDelete => 'Book deleted';

  @override
  String get auditFileReplaced => 'File replaced';

  @override
  String get auditInboxDelete => 'Deleted from inbox';

  @override
  String get auditInboxImport => 'Imported from inbox';

  @override
  String get auditMetadataEdit => 'Metadata changed';

  @override
  String get auditMissingIgnored => 'Missing books ignored';

  @override
  String get auditOidcUser => 'User created via sign-in service';

  @override
  String get auditSettings => 'Settings changed';

  @override
  String get auditUpload => 'Uploaded';

  @override
  String get sectionBackups => 'Backups';

  @override
  String get sectionBackupsHint => 'Automatically at night and after changes';

  @override
  String get backupsIntro =>
      'Users, settings, reading progress, notes and shelves are backed up. The books themselves stay in your library folders. The last 7 backups of each kind are kept.';

  @override
  String get backupNow => 'Back up now';

  @override
  String get backupCreated => 'Backup created';

  @override
  String get backupsEmpty => 'No backups yet';

  @override
  String get backupRestore => 'Restore';

  @override
  String get backupRestoreConfirm =>
      'Restore this backup on the next server restart? Everything changed since then will be lost. The current state is backed up first.';

  @override
  String get backupRestoreStaged =>
      'Scheduled – will be restored on the next server restart';

  @override
  String get backupRestorePending =>
      'A backup will be restored on the next server restart.';

  @override
  String get backupRestoreCancelled => 'Restore cancelled';

  @override
  String get backupNightly => 'Nightly';

  @override
  String get backupChange => 'After a change';

  @override
  String get backupManual => 'Manual';

  @override
  String get backupBeforeRestore => 'Before restore';

  @override
  String get auditBackupCreated => 'Backup created';

  @override
  String get auditBackupRestore => 'Restore scheduled';

  @override
  String get auditBackupCancel => 'Restore cancelled';

  @override
  String get err_backup_not_found => 'This backup no longer exists.';

  @override
  String get stopPlayback => 'Stop playback';

  @override
  String get sectionNames => 'Authors, series & genres';

  @override
  String get sectionNamesHint => 'Rename and merge duplicates';

  @override
  String get renameName => 'Rename';

  @override
  String get renameNameHint => 'New name';

  @override
  String get renamed => 'Renamed';

  @override
  String get namesSearch => 'Search …';

  @override
  String get namesIntro =>
      'If the new name already exists, both are merged. Renamed genres are also applied to books added later.';

  @override
  String get err_invalid_name =>
      'Please enter a name (at most 200 characters).';

  @override
  String get err_name_not_found => 'This entry no longer exists.';

  @override
  String get auditNameRenamed => 'Renamed';

  @override
  String get tabHistory => 'History';

  @override
  String moreFromSeries(String series) {
    return 'More from “$series”';
  }

  @override
  String get similarBooks => 'Similar books';

  @override
  String get deleteBook => 'Delete book';

  @override
  String deleteBookConfirm(String title) {
    return 'Permanently delete “$title” and its file from the server? This cannot be undone.';
  }

  @override
  String get bookDeleted => 'Book deleted';

  @override
  String get yourRating => 'Your rating';

  @override
  String stars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stars',
      one: '1 star',
    );
    return '$_temp0';
  }

  @override
  String get noSessions =>
      'No sessions yet. Sessions of a minute or more are saved automatically while reading and listening.';

  @override
  String sessionsTotal(int count, String time) {
    return '$count sessions · $time in total';
  }

  @override
  String get err_delete_failed =>
      'The file could not be deleted. Please check the permissions of the books folder.';

  @override
  String get notebook => 'Notebook';

  @override
  String get notebookHint => 'All highlights, notes and bookmarks';

  @override
  String get notebookEmpty =>
      'No highlights or notes yet. Select a passage in the reader and it shows up here.';

  @override
  String get exportMarkdown => 'Download as Markdown';

  @override
  String get filters => 'Filters';

  @override
  String get statusUnread => 'Unread';

  @override
  String get statusReading => 'Reading';

  @override
  String get statusRead => 'Read';

  @override
  String get addTag => 'Add genre';

  @override
  String get tagsAll => 'All must match';

  @override
  String get tagsAny => 'Any one';

  @override
  String get publishedBetween => 'Published';

  @override
  String get yearFrom => 'From year';

  @override
  String get yearTo => 'To year';

  @override
  String get ratingAtLeast => 'Own rating at least';

  @override
  String get resetFilters => 'Reset';

  @override
  String get apply => 'Apply';

  @override
  String get viewOptions => 'View options';

  @override
  String get cardSize => 'Card size';

  @override
  String get cardSmall => 'Small';

  @override
  String get cardMedium => 'Medium';

  @override
  String get cardLarge => 'Large';

  @override
  String get collapseSeries => 'Collapse series';

  @override
  String get seriesNumberOnCover => 'Series number on cover';

  @override
  String get randomBook => 'Random book';

  @override
  String seriesVolumes(int count) {
    return '$count volumes';
  }

  @override
  String get continueListening => 'Continue listening';

  @override
  String get recentlyFinished => 'Recently finished';

  @override
  String get randomPicks => 'Random picks';

  @override
  String get customizeHome => 'Customize home page';

  @override
  String get customizeHomeHint =>
      'Switch what appears on the home page on or off and drag to reorder. Applies on all devices.';

  @override
  String homeLibraryRow(String name) {
    return 'New in “$name”';
  }

  @override
  String homeShelfRow(String name) {
    return 'Shelf “$name”';
  }

  @override
  String get wishlist => 'Wishlist';

  @override
  String get wishlistHint => 'Books you want to read';

  @override
  String get addToWishlist => 'Save for later';

  @override
  String get onWishlist => 'Saved';

  @override
  String get wishlistAdded => 'Added to your wishlist';

  @override
  String get wishlistRemoved => 'Removed from your wishlist';

  @override
  String get fieldLocked => 'Locked – scans and matching leave this alone';

  @override
  String get fieldLockedByEdit => 'Changed by hand – locked when you save';

  @override
  String get fieldUnlocked => 'Lock';

  @override
  String get lockAll => 'Lock all';

  @override
  String get unlockAll => 'Unlock all';

  @override
  String get locks => 'Locks';

  @override
  String lockAllConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Lock every detail of the $count books?',
      one: 'Lock every detail of this book?',
    );
    return '$_temp0 Scans and matching will no longer change them.';
  }

  @override
  String unlockAllConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Open every lock of the $count books?',
      one: 'Open every lock of this book?',
    );
    return '$_temp0 Scans and matching may change the details again.';
  }

  @override
  String get locksAlreadySo => 'That is already the case for all books.';

  @override
  String get rereadLibrary => 'Re-read from the files';

  @override
  String rereadLibraryConfirm(String name) {
    return 'Re-read all metadata of the library “$name” from its files?\n\nThis removes every lock in this library. What the files contain replaces the details in Cartarium, including what you entered by hand. Details that exist only in Cartarium stay.';
  }

  @override
  String get rereadLibraryAction => 'Re-read';

  @override
  String get coverLock => 'Cover';

  @override
  String get lockHint =>
      'What you change by hand is locked when you save (padlock). Neither scans nor matching change locked details.';

  @override
  String get applyMetadata => 'Apply details';

  @override
  String get applyAll => 'All';

  @override
  String get applyMissing => 'Missing only';

  @override
  String get cover => 'Cover';

  @override
  String get err_provider_disabled => 'This metadata source is switched off.';

  @override
  String get err_provider_not_configured =>
      'This metadata source needs a key in the server settings.';

  @override
  String get autoReadSection => 'Mark as read automatically';

  @override
  String autoReadAt(int percent) {
    return 'E-books and comics from $percent %';
  }

  @override
  String autoHeardAt(int percent) {
    return 'Audiobooks from $percent %';
  }

  @override
  String get settingsSources => 'Metadata sources';

  @override
  String get settingsSourcesHint =>
      'Which sources are offered under “Search metadata”. Open Library, the German National Library and Audible need no key. Hardcover and Comic Vine need a free key from their website; for Google Books it is optional, but without one Google often finds nothing.';

  @override
  String get settingHardcover => 'Hardcover token (hardcover.app/account/api)';

  @override
  String get settingComicVine => 'Comic Vine key (comicvine.gamespot.com/api)';

  @override
  String get settingGoogleKey => 'Google Books key (optional)';

  @override
  String get statistics => 'Statistics';

  @override
  String get statisticsHint => 'Reading time, finished books, library figures';

  @override
  String get statsYou => 'You';

  @override
  String get statsTime => 'Reading and listening time';

  @override
  String get statsSessions => 'Sessions';

  @override
  String get statsFinished => 'Finished';

  @override
  String get statsInProgress => 'In progress';

  @override
  String get statsLast30 => 'Last 30 days';

  @override
  String get statsLibrary => 'Library';

  @override
  String get statsBooks => 'Books in total';

  @override
  String get statsSize => 'Storage';

  @override
  String get statsListening => 'Audiobooks in total';

  @override
  String get blockedTags => 'Blocked genres';

  @override
  String get blockedTagsHint =>
      'Comma-separated, e.g. “Horror, Erotica”. The user does not see books with these genres.';

  @override
  String get ownEmail => 'Email address';

  @override
  String get ownEmailHint => 'Not set – suggested when sending to an e-reader';

  @override
  String get err_invalid_email => 'Please enter a valid email address.';

  @override
  String get settingMaxUpload => 'Largest upload in MB (empty = 2048)';

  @override
  String get orderNavigation => 'Customize menu';

  @override
  String statusNew(int count) {
    return '$count new';
  }

  @override
  String statusMissing(int count) {
    return '$count missing';
  }

  @override
  String get statusRestorePending => 'Restart needed';

  @override
  String get err_network_not_allowed =>
      'The server only accepts connections from the home network or via VPN.';

  @override
  String get readerLoading => 'Loading book';

  @override
  String readerLoaded(String received, String total) {
    return '$received of $total';
  }

  @override
  String get pdfStripLabel => 'Scroll PDFs vertically';

  @override
  String get pdfStripHint =>
      'All pages below each other instead of turning pages';

  @override
  String libraryOverlapItem(String folder, String library) {
    return '“$folder” overlaps with “$library”';
  }

  @override
  String libraryOverlapConfirm(String list) {
    return 'Books in these folders would be read twice, because one folder lies inside the other:\n\n$list\n\nAdd anyway?';
  }

  @override
  String get libraryOverlapAction => 'Add anyway';

  @override
  String libraryOverlapCard(String library) {
    return 'Overlaps with “$library”: books appear twice';
  }

  @override
  String get scanWaiting => 'Waiting';

  @override
  String get matchTitle => 'Match online';

  @override
  String get matchByTitle => 'Title + author';

  @override
  String matchSourceNoKey(String name) {
    return '$name · key missing';
  }

  @override
  String get matchNoSources => 'No metadata source set up or selected.';

  @override
  String matchSummary(int hits, int sources, int merged) {
    return '$hits results from $sources sources, $merged duplicates merged';
  }

  @override
  String get back => 'Back';

  @override
  String get previous => 'Previous';

  @override
  String get next => 'Next';

  @override
  String matchHitOf(int n, int total) {
    return 'Result $n of $total';
  }

  @override
  String matchApplyFields(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Apply $count fields',
      one: 'Apply 1 field',
    );
    return '$_temp0';
  }

  @override
  String matchScore(int score) {
    return 'matches $score percent';
  }

  @override
  String get matchBest => 'Best match';

  @override
  String matchFillsEmpty(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'fills $count empty fields',
      one: 'fills 1 empty field',
    );
    return '$_temp0';
  }

  @override
  String get matchCompare => 'Compare';

  @override
  String matchEditions(int count) {
    return '$count editions merged';
  }

  @override
  String get fieldMissing => 'missing';

  @override
  String get matchSame => 'same';

  @override
  String get matchNow => 'Now';

  @override
  String get matchNewCover => 'New cover';

  @override
  String get matchLocked => 'locked';

  @override
  String get navMetadata => 'Metadata';

  @override
  String get metadataEditorHint =>
      'Check and edit the details of many books: search, filter, tick, change together';

  @override
  String get metadataAllLibraries => 'All libraries';

  @override
  String metadataMissing(String field) {
    return 'Missing: $field';
  }

  @override
  String metadataOnlySelection(int count) {
    return '$count from the library';
  }

  @override
  String metadataCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books',
      one: '1 book',
    );
    return '$_temp0';
  }

  @override
  String metadataCountMore(int count) {
    return '$count books loaded, more available';
  }

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get selectAllResults => 'Select all results';

  @override
  String get selectAll => 'Select all';

  @override
  String get clearSelection => 'Clear selection';

  @override
  String get select => 'Select';

  @override
  String get openInMetadata => 'Open in metadata';

  @override
  String get seriesIndexShort => 'No.';

  @override
  String metadataBookOf(int n, int total) {
    return 'Book $n of $total';
  }

  @override
  String get metadataDetails => 'Details';

  @override
  String get matchTab => 'Match';

  @override
  String bulkTitle(int count) {
    return 'Edit $count books';
  }

  @override
  String get bulkHint =>
      'Only what you change in a field is changed – on all selected books.';

  @override
  String get bulkFields => 'Fields';

  @override
  String get replaceTab => 'Find and replace';

  @override
  String get numbersSequential => 'Sequential';

  @override
  String get numbersFrom => 'from';

  @override
  String get numbersClear => 'Remove number';

  @override
  String get numbersOrderHint => 'in table order';

  @override
  String get tagsAdd => 'Add';

  @override
  String get tagsRemove => 'Remove';

  @override
  String get tagsReplace => 'Replace';

  @override
  String get tagsReplaceFrom => 'These genres …';

  @override
  String get tagsReplaceTo => '… replace with';

  @override
  String get bulkLockHint =>
      'What you change here is locked: scans and matching leave it alone.';

  @override
  String get preview => 'Preview';

  @override
  String get previewTitle => 'Review changes';

  @override
  String get previewNothing =>
      'Nothing to change: the books already have these details.';

  @override
  String previewSummary(int changed, int same) {
    String _temp0 = intl.Intl.pluralLogic(
      changed,
      locale: localeName,
      other: '$changed books change',
      one: '1 book changes',
    );
    return '$_temp0, $same stay the same.';
  }

  @override
  String previewApply(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Change $count books',
      one: 'Change 1 book',
    );
    return '$_temp0';
  }

  @override
  String saving(int n, int total) {
    return 'Saving $n of $total …';
  }

  @override
  String savedBooks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books saved',
      one: '1 book saved',
    );
    return '$_temp0';
  }

  @override
  String get replaceField => 'Field';

  @override
  String get replaceFind => 'Find';

  @override
  String get replaceWith => 'Replace with';

  @override
  String get replaceWhole => 'Whole entry must match';

  @override
  String get replaceCase => 'Match case';

  @override
  String get replaceNoMatch => 'Matches none of the selected books.';

  @override
  String replaceMatches(int count, int total, String example) {
    return 'Matches $count of $total books, e.g. “$example”';
  }

  @override
  String bulkMatchHint(int score) {
    return 'The best result of all sources is looked up for each book. From $score % it is preselected; check uncertain ones yourself.';
  }

  @override
  String bulkMatchLimit(int max, int total) {
    return 'Online match for the first $max of $total books.';
  }

  @override
  String get bulkMatchOnlyEmpty => 'Only fill empty fields';

  @override
  String get bulkMatchReplaceCover => 'Replace existing covers';

  @override
  String bulkMatchStart(int count) {
    return 'Match $count books online';
  }

  @override
  String bulkMatchRunning(int n, int total) {
    return '$n of $total looked up';
  }

  @override
  String bulkMatchApply(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Update $count books',
      one: 'Update 1 book',
    );
    return '$_temp0';
  }

  @override
  String bulkMatchFills(String fields) {
    return 'fills: $fields';
  }

  @override
  String get matchCheck => 'Check';

  @override
  String get matchSearch => 'Search';

  @override
  String get coverPresent => 'present';

  @override
  String unsavedFields(String title, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fields',
      one: '1 field',
    );
    return '$_temp0 changed in “$title”. Save or discard?';
  }

  @override
  String fieldsChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fields changed',
      one: '1 field changed',
    );
    return '$_temp0';
  }

  @override
  String matchSourceFailed(String name) {
    return '$name · unavailable';
  }

  @override
  String get coverEnlarge => 'Enlarge';

  @override
  String get settingsWriteFiles => 'Write to files';

  @override
  String get settingsWriteFilesHint =>
      'Also write every change straight into the book file: when saving, in bulk changes, in matching, when importing from the inbox and when renaming or removing authors, series and genres. Written are EPUB (including your own cover and the ISBN), CBZ (as ComicInfo.xml), PDF (title, authors, description, genres) and audiobooks. The details then survive re-reading the library. CBR, CB7, MOBI, AZW3 and FB2 cannot be written; if you wish, their details go into a file beside them. When off, the file stays unchanged until you choose “Write to file”.';

  @override
  String get settingWriteOnSave => 'Also write to the file when saving';

  @override
  String get err_saved_not_written => 'Saved, but not written to the file.';

  @override
  String get publisher => 'Publisher';

  @override
  String get tagPresent => 'Already there';

  @override
  String tagRestore(String tag) {
    return 'Add “$tag” again';
  }

  @override
  String tagRemove(String tag) {
    return 'Don’t add “$tag”';
  }

  @override
  String removeNameConfirm(String name, String books) {
    return 'Remove “$name” from all books? Affected: $books.\n\nThe books themselves stay. The server remembers this so the next scan won’t bring it back from the files. If “Also write to the file when saving” is on, the files are updated too.';
  }

  @override
  String get nameRemoved => 'Removed';

  @override
  String get canChangePassword => 'Can change own password';

  @override
  String get canChangePasswordHint => 'Turn off e.g. for a shared demo account';

  @override
  String get passwordFixed => 'Password fixed';

  @override
  String get err_password_change_disabled =>
      'Changing the password is disabled for this account.';

  @override
  String matchSeries(String name, String number) {
    return '$name · Vol. $number';
  }

  @override
  String matchIssues(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count issues',
      one: '1 issue',
    );
    return '$_temp0';
  }

  @override
  String get autoMatch => 'Automatic matching';

  @override
  String get autoMatchHint =>
      'Looks up metadata online and only takes over sure matches. Everything else waits in “Review matches”.';

  @override
  String get autoMatchFor => 'Automatic matching for this library';

  @override
  String get autoMatchWhen => 'When';

  @override
  String get autoMatchOnScan => 'New books right after scanning';

  @override
  String get autoMatchNightly => 'Catch up on books with gaps at night';

  @override
  String get autoMatchNightlyLimit => 'At most per night';

  @override
  String get autoMatchRunNow => 'Start now for this library';

  @override
  String autoMatchStatus(int unmatched, int queued) {
    return '$unmatched books never matched · $queued waiting';
  }

  @override
  String autoMatchQueued(int count) {
    return '$count books queued';
  }

  @override
  String get autoMatchWhat => 'What is taken over';

  @override
  String get autoMatchOnlyEmpty => 'Only fill empty fields';

  @override
  String get autoMatchOverwrite => 'Also overwrite existing';

  @override
  String get autoMatchNever =>
      'Locked fields are never touched. Matching never changes authors, and the title only when ticked; a title taken from the file name counts as empty. Genres are added, existing ones stay. Page count and duration are only filled where the file itself provides none.';

  @override
  String get autoMatchFile =>
      'Files are only written when “Also write to the file when saving” is on.';

  @override
  String get autoMatchSources => 'Sources in this order';

  @override
  String get autoMatchSourcesHint =>
      'Pick what suits this library; drag to reorder.';

  @override
  String get autoMatchSafe => 'When a match counts as sure';

  @override
  String get autoMatchSafeHint => 'Applies to this library only.';

  @override
  String get autoMatchIsbn => 'Same ISBN';

  @override
  String get autoMatchIsbnHint => 'always counts as sure';

  @override
  String get autoMatchMinScore => 'At least “matches”';

  @override
  String get autoMatchMinScoreHint => 'Title, author and year together';

  @override
  String get autoMatchLead => 'Lead over the second best match';

  @override
  String get autoMatchLeadHint =>
      'If two books are almost level it is unclear which one is meant. Other editions of the same book do not count.';

  @override
  String autoMatchLeadValue(int n) {
    return '$n percentage points';
  }

  @override
  String get autoMatchBonus => 'Number before the title matches the volume';

  @override
  String get autoMatchBonusHint =>
      '“005 - …” and volume 5 at the source: 5 points more, the title stays';

  @override
  String get autoMatchComic => 'Comics: series and issue number must match';

  @override
  String get scoreInfo => 'How “matches” is counted';

  @override
  String get scoreInfoIntro =>
      'Every match is compared with your book. The points make up the percentage, at most 100.';

  @override
  String get scoreTitleSame => 'Title exactly the same';

  @override
  String get scoreTitleStart => 'Title starts the same (e.g. with subtitle)';

  @override
  String get scoreTitlePart => 'Title only partly the same';

  @override
  String get scoreTitlePartValue => 'up to 50';

  @override
  String get scoreAuthor => 'Author matches (surname)';

  @override
  String get scoreComic => 'Comics: series and issue match (instead of author)';

  @override
  String get scoreYear => 'Year matches';

  @override
  String get scoreBand => 'Number before the title = volume at the source';

  @override
  String get scoreIsbn => 'Same ISBN';

  @override
  String get scoreIsbnValue => '90 to 100';

  @override
  String get scoreNumberNote =>
      'The number before the title (“005 - ”) is ignored for the title.';

  @override
  String get scoreExample =>
      'Example: “005 - Borkumer Inselglitzer” by Dörte Jensen against “Borkumer Inselglitzer. Ostfrieslandkrimi”, volume 5: title starts the same 48 + author 30 + volume 5 = 83 %.';

  @override
  String get scoreLeadNote =>
      'Lead: if the best match has 82 % and another book 78 %, both are almost equally good. Then the book goes to “Review matches”, even above the minimum.';

  @override
  String get reviewMatches => 'Review matches';

  @override
  String get reviewMatchesHint =>
      'Matches the automatic matching did not take over on its own';

  @override
  String reviewTab(int n) {
    return 'Review · $n';
  }

  @override
  String appliedTab(int n) {
    return 'Taken over · $n';
  }

  @override
  String noHitTab(int n) {
    return 'No match · $n';
  }

  @override
  String autoMatchRunning(String library, int n) {
    return 'Running: $library · $n waiting';
  }

  @override
  String acceptAbove(int n) {
    return 'Take over all from $n %';
  }

  @override
  String acceptAboveConfirm(int n) {
    return 'Take over all matches with at least $n %? Each one can be undone separately.';
  }

  @override
  String acceptedCount(int n) {
    return '$n taken over';
  }

  @override
  String seriesReadOf(int read, int count) {
    return '$read/$count';
  }

  @override
  String get clearQueue => 'Clear';

  @override
  String get clearQueueConfirm =>
      'The waiting books will not be matched. Books already reviewed, taken over or without a hit stay. Clear the queue?';

  @override
  String get takeOver => 'Take over';

  @override
  String get compareHit => 'Compare';

  @override
  String get skipHit => 'Skip';

  @override
  String get undoHit => 'Undo';

  @override
  String get undone => 'Undone';

  @override
  String get searchMyself => 'Search myself';

  @override
  String get nothingToReview => 'Nothing to review.';

  @override
  String get reasonIsbn => 'same ISBN';

  @override
  String get reasonScore => 'sure match';

  @override
  String get reasonManual => 'taken over by hand';

  @override
  String get reasonBelowMin => 'below the minimum';

  @override
  String get reasonClose => 'two books almost equally good';

  @override
  String get reasonComic => 'series or issue does not match';

  @override
  String get reasonNoHit => 'nothing found';

  @override
  String statusReview(int n) {
    return '$n to review';
  }

  @override
  String get showControls => 'Show sorting and filters';

  @override
  String get hideControls => 'Hide sorting and filters';

  @override
  String get sortAscending => 'Ascending';

  @override
  String get sortDescending => 'Descending';

  @override
  String activeFilters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count filters',
      one: '1 filter',
    );
    return '$_temp0';
  }

  @override
  String get err_provider_paused =>
      'This source is paused (request limit reached or unavailable). Please try again later.';

  @override
  String providerPausedUntil(String provider, String time) {
    return '$provider paused until $time (limit reached or unavailable)';
  }

  @override
  String get err_comic_unreadable =>
      'This comic cannot be unpacked. It is damaged, has a password, or is packed in a way Cartarium cannot read.';

  @override
  String get autoSleep => 'Turn on automatically at night';

  @override
  String get autoSleepHint =>
      'Starts by itself when you listen during this period. If you turn it off, it stays off until the period ends.';

  @override
  String get autoSleepFrom => 'From';

  @override
  String get autoSleepTo => 'To';

  @override
  String get bookFolders => 'Book folders';

  @override
  String get navAudiodramas => 'Audio dramas';

  @override
  String get hideAudiodramas => 'Hide audio dramas';

  @override
  String get customizeMenuHint =>
      'Drag to reorder. The switch hides an entry from the menu.';

  @override
  String showInMenu(String name) {
    return 'Show $name in the menu';
  }

  @override
  String get audioUnitQuestion => 'What counts as one title?';

  @override
  String get audioUnitFolder => 'Each folder';

  @override
  String get audioUnitFile => 'Each file';

  @override
  String get audioUnitFolderHint =>
      'All files in a folder belong together, e.g. chapters or CDs.';

  @override
  String get audioUnitFileHint =>
      'Each file is a title of its own, even if many share a folder.';

  @override
  String get audioUnitChangeConfirm =>
      'The library will be read again and split differently. Listening progress is kept for only some of the titles.';

  @override
  String get audioUnitChangeAction => 'Change';

  @override
  String get err_library_scanning =>
      'The library is being scanned right now. Please try again afterwards.';

  @override
  String get imprintTitle => 'Legal notice';

  @override
  String get imprintBasis =>
      'Information pursuant to § 5 DDG (German Digital Services Act)';

  @override
  String get imprintBody =>
      '**Provider**\nPeter Schäfer\nMartin-Luther-Straße 6\n72108 Rottenburg am Neckar\nGermany\n\n**Contact**\nPhone: +49 171 1406028\nEmail: info@retropeter.de\n\n**Responsible for the content**\nPeter Schäfer, address as above\n\n**Note**\nCartarium is an open-source project (AGPL v3 or later). The name and logo are not covered by the licence.';

  @override
  String get privacyScope =>
      'for the Cartarium apps and www.cartarium.de · Last updated: December 2026';

  @override
  String get privacyWebsite => 'Full text including the website';

  @override
  String get privacyShortTitle => 'In short';

  @override
  String get privacyShortBody =>
      'Cartarium does not build user profiles and does not track you. The app only talks to the Cartarium server you enter yourself. There is no account with us, no advertising and no analytics.';

  @override
  String get privacyControllerTitle => 'Controller';

  @override
  String get privacyControllerBody =>
      'Peter Schäfer\nMartin-Luther-Straße 6\n72108 Rottenburg am Neckar\nGermany\nPhone: +49 171 1406028\nEmail: info@retropeter.de\nFurther details in the legal notice.';

  @override
  String get privacyAppsTitle => 'The apps (Android and iOS)';

  @override
  String get privacyAppsBody =>
      'The apps are clients for self-hosted Cartarium servers. They do not send any data to us.\n\n**Connection to your server only.** The apps only connect to the server address you enter. The operator of that server – usually you – is responsible for processing there (accounts, books, reading progress, notes). The apps accept unencrypted http only for addresses on your local network and in a VPN; everywhere else they require https. If you sign in with OIDC, the app opens the page of the provider the operator has configured.\n\n**Stored on your device.** Server address, your sign-in, your user name, your settings, recently opened books in the cache and the books you deliberately save for offline use, including reading progress. The sign-in consists of access keys, not your password, and is kept in the protected key store of the system (Android Keystore or iOS Keychain). Books and settings are stored unencrypted in the app\'s own area. This data does not leave your device except to your server.\n\n**Files, camera and microphone.** The apps use neither camera nor microphone. They only access files and photos when you pick something to upload; it is sent to your server and nowhere else. Notifications are only used to control audiobook playback.\n\n**No analytics, no advertising, no crash reports** to us or third parties.\n\n**Deletion.** If you sign out, the app deletes the sign-in, the cache and the books saved for offline use. Uninstalling deletes books and settings. On iOS the sign-in remains in the keychain of the device; sign out in the app first if you do not want that.';

  @override
  String get privacyServerTitle => 'Server and web interface';

  @override
  String get privacyServerBody =>
      'The server software is run by you or another operator. Accounts (user name, display name, password only as a hash, an email address if you add one), reading progress, reading times, notes, ratings, shelves and the wish list are stored there unencrypted and can be read by the operator. On every sign-in and every failed attempt the server writes the user name and IP address to its log; the entries stay as long as Docker keeps the container log.\n\n**What the server sends out.** The metadata search and automatic matching, when switched on, send search terms such as title, author or ISBN to Open Library, Google Books, the German National Library, Audible, Hardcover or Comic Vine (the last two only with your own key) and load covers from there and from archive.org. Each source can be switched off in the settings. Sending by email uses the configured mail server, signing in with OIDC the configured provider. Otherwise the server sends nothing out, not to us either.\n\n**Web interface.** It keeps your sign-in and your settings in your browser\'s local storage. It sets no cookies. Anyone running a server for others has to inform about the processing themselves.';

  @override
  String get privacyStoresTitle => 'App Store and GitHub';

  @override
  String get privacyStoresBody =>
      'When you get Cartarium through TestFlight or the App Store, as an APK from GitHub or as a server image from the GitHub Container Registry, Apple or GitHub process data under their own privacy policies. From there we receive at most aggregated statistics that do not identify you.';

  @override
  String get privacyRightsTitle => 'Your rights';

  @override
  String get privacyRightsBody =>
      'You have the right of access, rectification, erasure, restriction of processing, data portability and objection (Art. 15–21 GDPR). Please contact the address above. You can also lodge a complaint with a data protection supervisory authority, for example the State Commissioner for Data Protection and Freedom of Information of Baden-Württemberg.';

  @override
  String get err_http_not_local =>
      'The app only connects without encryption (http) inside your own network. Please use https for this address.';

  @override
  String get err_invalid_server_url => 'This is not a valid server address.';

  @override
  String get err_certificate =>
      'The server\'s certificate is not valid, so the app does not connect.';

  @override
  String get err_wrong_server => 'This is not a Cartarium server.';

  @override
  String discSummary(int count, String size, String duration) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    String _temp1 = intl.Intl.selectLogic(duration, {
      'none': '',
      'other': ' · $duration',
    });
    return '$_temp0 · $size$_temp1';
  }

  @override
  String titleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titles',
      one: '1 title',
      zero: 'No titles',
    );
    return '$_temp0';
  }

  @override
  String libraryGroupInfo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count libraries',
      one: '1 library',
    );
    return '$_temp0';
  }

  @override
  String get perFolder => 'per folder';

  @override
  String get perFile => 'per file';

  @override
  String get libraryActions => 'Actions';

  @override
  String get libraryKind => 'Library type';

  @override
  String get libraryKindEbookHint =>
      'Shown under “Library”. Audio files are skipped, CBZ, CBR and CB7 appear under “Comics”.';

  @override
  String get libraryKindComicHint =>
      'Shown under “Comics”, PDF and EPUB included. Audio files are skipped.';

  @override
  String get libraryKindAudioHint =>
      'Audio files only; e-books, comics and PDFs are skipped.';

  @override
  String libraryKindChangeConfirm(String kind) {
    return 'The library will be read again as “$kind”. Anything that doesn\'t fit disappears from Cartarium together with its reading and listening progress. The files themselves stay untouched.';
  }

  @override
  String get libraryKindMissing => 'Type not set yet';

  @override
  String get libraryKindMissingHint =>
      'These libraries come from an older version and still take in everything. Set what each one is. From then on it only takes in what fits.';

  @override
  String get libraryKindSet => 'Set type';

  @override
  String get libraryKindSettings => 'Library type';

  @override
  String get err_wrong_library_kind =>
      'This file doesn\'t fit the type of the selected library.';

  @override
  String get navComics => 'Comics';

  @override
  String get navMore => 'More';

  @override
  String get libraryKindMissingOne =>
      'This library comes from an older version and still takes in everything. Once you set its type, it only takes in what fits.';

  @override
  String get settingsScan => 'Library scan';

  @override
  String get settingsScanHint => 'How the server reads new and changed files.';

  @override
  String get settingFastScan => 'Fast library scan';

  @override
  String get settingFastScanHint =>
      'Reads several books at the same time instead of one after another.';

  @override
  String get settingFastScanWarning =>
      'Needs considerably more processing power, memory and disk access. On weaker NAS devices the server responds more slowly during the scan. Still only one library is scanned at a time.';

  @override
  String get settingWriteSidecar => 'Otherwise put a file beside it';

  @override
  String get settingWriteSidecarHint =>
      'For formats that cannot be written: MOBI, AZW3, FB2, CBR and CB7. Example: Book.mobi.opf';

  @override
  String get settingsConvertComics => 'Convert comics';

  @override
  String get settingsConvertComicsHint =>
      'A CBZ can be written and opens in the reader at once, CBR and CB7 cannot. What cannot be converted (password, damaged, name already taken) stays as it is and is listed in the log.';

  @override
  String get settingConvertComics => 'Convert CBR and CB7 to CBZ';

  @override
  String get settingConvertComicsHint =>
      'When scanning and when importing from the inbox.';

  @override
  String get settingConvertComicsWarning =>
      'The original is deleted as soon as the new CBZ has been checked. This cannot be undone.';

  @override
  String convertComicsConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comics will be converted at the next scan.',
      one: '1 comic will be converted at the next scan.',
      zero: 'There is no CBR or CB7 in the libraries at the moment.',
    );
    return 'Convert CBR and CB7 to CBZ?\n\n$_temp0 New ones arrive as CBZ from now on. The originals are deleted as soon as the new file has been checked. This cannot be undone.';
  }

  @override
  String get convertComicsAction => 'Convert';

  @override
  String get auditComicsConverted => 'Comics converted to CBZ';

  @override
  String get auditComicsNotConverted => 'Comics not converted';

  @override
  String taskAutoMatch(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books left',
      one: '1 book left',
    );
    return 'Metadata matching: $_temp0';
  }

  @override
  String taskAutoMatchIn(String library, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books left',
      one: '1 book left',
    );
    return 'Metadata matching: $library, $_temp0';
  }

  @override
  String taskAutoMatchPaused(String provider, String time) {
    return '$provider paused until $time';
  }

  @override
  String get auditAutoMatchRun => 'Matching started';

  @override
  String get auditAutoMatchCleared => 'Matching queue cleared';

  @override
  String get auditAutoMatchSetting => 'Matching configured';

  @override
  String get auditAutoMatchAccept => 'Match accepted';

  @override
  String get auditAutoMatchAcceptAll => 'All matches accepted';

  @override
  String get auditAutoMatchUndo => 'Match undone';

  @override
  String get auditMetadataBulkEdit => 'Several books edited';

  @override
  String get auditWrittenToFile => 'Written to file';

  @override
  String get auditMissingDeleted => 'Missing books deleted';

  @override
  String get auditNameRemoved => 'Name removed';

  @override
  String get auditLibraryReread => 'Library re-read from the files';

  @override
  String get auditBookSent => 'Sent to eReader';

  @override
  String get auditEmailTest => 'Test email sent';

  @override
  String matchStepOf(int n, int total) {
    return '$n of $total';
  }

  @override
  String matchTakeNext(int count) {
    return 'Apply $count & next';
  }

  @override
  String get matchNothingPicked => 'Nothing selected';

  @override
  String get matchDoneNext => 'Done & next';

  @override
  String get matchOtherHits => 'Other matches';

  @override
  String get matchShowAll => 'Show all fields';

  @override
  String get matchShowDiff => 'Show differences only';

  @override
  String get subtitle => 'Subtitle';

  @override
  String get edition => 'Edition';

  @override
  String get abridgement => 'Version';

  @override
  String get abridged => 'Abridged';

  @override
  String get unabridged => 'Unabridged';

  @override
  String get unknown => 'Unknown';

  @override
  String get credits => 'Other contributors';

  @override
  String get roleTranslator => 'Translator';

  @override
  String get rolePenciller => 'Penciller';

  @override
  String get roleInker => 'Inker';

  @override
  String get roleColorist => 'Colorist';

  @override
  String get roleLetterer => 'Letterer';

  @override
  String get roleCoverArtist => 'Cover artist';

  @override
  String get roleEditor => 'Editor';

  @override
  String get storyArc => 'Story arc';

  @override
  String get storyArcs => 'Story arcs';

  @override
  String get storyArcPart => 'Part';

  @override
  String get addStoryArc => 'Another story arc';

  @override
  String taskReread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books left',
      one: '1 book left',
    );
    return 'Re-reading books: $_temp0';
  }

  @override
  String get taskRereadHint =>
      'Once after the update: full-size covers and new details from the files';

  @override
  String get bulkDiffers => 'Different';

  @override
  String get bulkForAll => 'Change for all';

  @override
  String bulkFieldForAll(String field, int count) {
    return '$field · for all $count';
  }

  @override
  String bulkClearsAll(String field, int count) {
    return 'Leaving it empty clears $field on all $count';
  }

  @override
  String bulkSomeLocked(int locked, int count) {
    return 'Locked on $locked of $count – tap to lock on all';
  }
}
