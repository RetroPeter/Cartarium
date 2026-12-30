// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class LDe extends L {
  LDe([String locale = 'de']) : super(locale);

  @override
  String get appName => 'Cartarium';

  @override
  String get ok => 'OK';

  @override
  String get aboutCoffee =>
      'Wenn du das Projekt unterstützen willst, freue ich mich über einen Kaffee. Cartarium bleibt kostenlos und freie Software.';

  @override
  String get aboutLicence =>
      'Freie Software unter der GNU Affero General Public License, Version 3 oder neuer.';

  @override
  String get aboutSource => 'Quellcode';

  @override
  String get aboutReport => 'Problem melden';

  @override
  String get aboutNotesTitle => 'Zweckbestimmung und Hinweise';

  @override
  String get aboutNote1Title => '1. Wofür Cartarium gedacht ist.';

  @override
  String get aboutNote1Text =>
      'Deine eigene Bibliothek mit E-Books, Comics, Hörbüchern und Hörspielen auf deinem eigenen Server – zum Lesen und Hören in der App und im Browser.';

  @override
  String get aboutNote2Title => '2. Was Cartarium nicht macht.';

  @override
  String get aboutNote2Text =>
      'Es beschafft keine Bücher, entfernt keinen Kopierschutz und schickt keine Daten an den Entwickler.';

  @override
  String get aboutNote3Title => '3. Deine Dateien.';

  @override
  String get aboutNote3Text =>
      'Metadaten schreibt der Server nur auf Wunsch in die Buchdateien, und zwar über eine geprüfte Kopie. Cartarium ersetzt keine Datensicherung.';

  @override
  String get aboutNote4Title => '4. Betrieb.';

  @override
  String get aboutNote4Text =>
      'Gedacht für das Heimnetz oder den Zugriff per VPN. Wer den Server direkt aus dem Internet erreichbar macht, ist selbst für Absicherung und Updates verantwortlich.';

  @override
  String get aboutNote5Title => '5. Daten sichern.';

  @override
  String get aboutNote5Text =>
      'Den Datenordner des Servers mit der nächtlichen Sicherung und deine Bücher regelmäßig zusätzlich auf einem anderen Datenträger sichern.';

  @override
  String get aboutNote6Title => '6. Open Source.';

  @override
  String get aboutNote6Text =>
      'Kostenlos und außerhalb einer Geschäftstätigkeit bereitgestellt; der Quellcode ist öffentlich.';

  @override
  String get aboutNote7Title => '7. Updates.';

  @override
  String get aboutNote7Text =>
      'Fehlerbehebungen und Sicherheits-Updates nach Möglichkeit. Bitte immer die aktuelle Version nutzen.';

  @override
  String get aboutNote8Title => '8. Kontakt.';

  @override
  String get aboutNote8Text =>
      'Fehler und Sicherheitslücken bitte über „Problem melden“ auf GitHub melden.';

  @override
  String get privacyTitle => 'Datenschutz';

  @override
  String get zoomFitHeight => 'Seitenhöhe';

  @override
  String get spreadCover => 'Titelseite einzeln';

  @override
  String get spreadCoverHint =>
      'Wie im gedruckten Buch; aus: Seite 1 und 2 nebeneinander';

  @override
  String get rtlLabel => 'Von rechts nach links';

  @override
  String get rtlHint => 'Leserichtung für Manga';

  @override
  String get slideshowInterval => 'Diashow: Sekunden je Seite';

  @override
  String get slideshowStart => 'Diashow starten';

  @override
  String get slideshowStop => 'Diashow beenden';

  @override
  String get columnsLabel => 'Spalten auf breiten Bildschirmen';

  @override
  String get columnGap => 'Abstand zwischen den Spalten';

  @override
  String get gapNarrow => 'Schmal';

  @override
  String get gapMedium => 'Mittel';

  @override
  String get gapWide => 'Breit';

  @override
  String get copyText => 'Kopieren';

  @override
  String get copied => 'Kopiert';

  @override
  String get bookInfo => 'Über dieses Buch';

  @override
  String get dragToReorder => 'Ziehen zum Verschieben';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get save => 'Speichern';

  @override
  String get delete => 'Löschen';

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get close => 'Schließen';

  @override
  String get add => 'Hinzufügen';

  @override
  String get edit => 'Bearbeiten';

  @override
  String get saved => 'Gespeichert';

  @override
  String get loading => 'Wird geladen …';

  @override
  String get errorNetwork =>
      'Server nicht erreichbar. Prüfe die Adresse und deine Verbindung.';

  @override
  String get errorApp =>
      'In der App ist ein unerwarteter Fehler aufgetreten. Bitte versuche es noch einmal.';

  @override
  String get errorAppWeb =>
      'In der App ist ein unerwarteter Fehler aufgetreten. Einzelheiten stehen in der Konsole des Browsers (F12).';

  @override
  String errorGeneric(String code) {
    return 'Etwas ist schiefgelaufen ($code).';
  }

  @override
  String get err_invalid_credentials =>
      'Benutzername oder Passwort ist falsch.';

  @override
  String get err_too_many_attempts =>
      'Zu viele Fehlversuche. Bitte warte 15 Minuten.';

  @override
  String get err_unauthorized => 'Bitte melde dich erneut an.';

  @override
  String get err_forbidden => 'Dafür fehlen dir die Rechte.';

  @override
  String get err_already_exists => 'Das gibt es schon.';

  @override
  String get err_already_set_up => 'Der Server ist schon eingerichtet.';

  @override
  String get err_password_too_short =>
      'Das Passwort ist zu kurz (mindestens 8 Zeichen).';

  @override
  String get err_password_too_long => 'Das Passwort ist zu lang.';

  @override
  String get err_wrong_password => 'Das aktuelle Passwort stimmt nicht.';

  @override
  String get err_invalid_username => 'Ungültiger Benutzername.';

  @override
  String get err_path_not_found => 'Ordner nicht gefunden.';

  @override
  String get err_paths_required => 'Bitte mindestens einen Ordner angeben.';

  @override
  String get err_name_required => 'Bitte einen Namen angeben.';

  @override
  String get err_cannot_delete_self => 'Du kannst dich nicht selbst löschen.';

  @override
  String get err_cannot_demote_self =>
      'Du kannst dir die Admin-Rechte nicht selbst entziehen.';

  @override
  String get err_provider_unavailable =>
      'Die Metadatenquelle ist gerade nicht erreichbar.';

  @override
  String get err_write_failed =>
      'Schreiben in die Datei fehlgeschlagen. Das Original ist unverändert.';

  @override
  String get err_unsupported_file => 'Dieses Format wird nicht unterstützt.';

  @override
  String get err_email_failed =>
      'Die Mail ging nicht raus. Prüfe SMTP-Server, Port, Benutzer und Passwort.';

  @override
  String get err_email_not_configured =>
      'E-Mail ist auf dem Server nicht eingerichtet.';

  @override
  String get err_oidc_failed =>
      'Anmeldung über den Anmeldedienst fehlgeschlagen.';

  @override
  String get err_book_not_found => 'Buch nicht gefunden.';

  @override
  String get serverAddress => 'Server-Adresse';

  @override
  String get serverAddressHint =>
      'z. B. 192.168.178.30:6060 oder https://buecher.example.org';

  @override
  String get username => 'Benutzername';

  @override
  String get password => 'Passwort';

  @override
  String get stayLoggedIn => 'Angemeldet bleiben';

  @override
  String get login => 'Anmelden';

  @override
  String get loginWelcome => 'Willkommen zurück in deinem Archiv';

  @override
  String get or => 'oder';

  @override
  String loginWith(String provider) {
    return 'Mit $provider anmelden';
  }

  @override
  String get setupTitle => 'Server einrichten';

  @override
  String get setupIntro =>
      'Lege das erste Konto an. Es bekommt alle Admin-Rechte.';

  @override
  String get setupCreate => 'Konto anlegen';

  @override
  String get displayName => 'Anzeigename';

  @override
  String get passwordRepeat => 'Passwort wiederholen';

  @override
  String get passwordsDiffer => 'Die Passwörter stimmen nicht überein.';

  @override
  String get fieldRequired => 'Bitte ausfüllen';

  @override
  String get connect => 'Verbinden';

  @override
  String get changeServer => 'Server wechseln';

  @override
  String get navHome => 'Start';

  @override
  String get navLibrary => 'Bibliothek';

  @override
  String get navAudiobooks => 'Hörbücher';

  @override
  String get navShelves => 'Regale';

  @override
  String get navSearch => 'Suche';

  @override
  String get navSettings => 'Einstellungen';

  @override
  String get navUsers => 'Benutzer';

  @override
  String get navProfile => 'Profil';

  @override
  String get mainNavigation => 'Hauptnavigation';

  @override
  String get continueReading => 'Weiterlesen';

  @override
  String get newInArchive => 'Neu im Archiv';

  @override
  String get yourShelves => 'Deine Regale';

  @override
  String get emptyLibrary =>
      'Noch keine Bücher. Lege in der Verwaltung eine Bibliothek an.';

  @override
  String get emptyLibraryUser => 'Noch keine Bücher sichtbar.';

  @override
  String get showAll => 'Alle anzeigen';

  @override
  String get filterAll => 'Alle';

  @override
  String get kindEbook => 'E-Books';

  @override
  String get kindComic => 'Comics';

  @override
  String get kindAudiobook => 'Hörbücher';

  @override
  String get sortBy => 'Sortieren';

  @override
  String get sortTitle => 'Titel';

  @override
  String get sortAdded => 'Zuletzt hinzugefügt';

  @override
  String get sortSeries => 'Reihe';

  @override
  String get searchHint => 'Titel, Autor, Reihe suchen …';

  @override
  String get noResults => 'Keine Treffer.';

  @override
  String get gridView => 'Rasteransicht';

  @override
  String get listView => 'Listenansicht';

  @override
  String percentDone(Object percent) {
    return '$percent %';
  }

  @override
  String get read => 'Lesen';

  @override
  String get listen => 'Anhören';

  @override
  String continueAt(Object percent) {
    return 'Weiterlesen · $percent %';
  }

  @override
  String get download => 'Herunterladen';

  @override
  String get sendToReader => 'An E-Reader senden';

  @override
  String get removeFromShelf => 'Aus Regal entfernen';

  @override
  String get tabOverview => 'Übersicht';

  @override
  String get tabMetadata => 'Metadaten';

  @override
  String get tabFiles => 'Dateien';

  @override
  String get format => 'Format';

  @override
  String get language => 'Sprache';

  @override
  String get published => 'Erschienen';

  @override
  String get series => 'Reihe';

  @override
  String get seriesIndex => 'Band';

  @override
  String get isbn => 'ISBN';

  @override
  String get title => 'Titel';

  @override
  String get authors => 'Autoren';

  @override
  String get authorsHint => 'Mehrere mit Komma trennen';

  @override
  String get narrators => 'Sprecher';

  @override
  String get description => 'Beschreibung';

  @override
  String get searchMetadata => 'Metadaten suchen';

  @override
  String get writeToFile => 'In Datei schreiben';

  @override
  String get writeToFileHint =>
      'Schreibt zuerst in eine Kopie, prüft sie und ersetzt erst dann die Datei.';

  @override
  String get writtenToFile => 'In die Datei geschrieben.';

  @override
  String get markRead => 'Als gelesen markieren';

  @override
  String get markUnread => 'Als ungelesen markieren';

  @override
  String pageCount(int count) {
    return '$count Seiten';
  }

  @override
  String get duration => 'Dauer';

  @override
  String get size => 'Größe';

  @override
  String get added => 'Hinzugefügt';

  @override
  String metadataResults(String provider) {
    return 'Treffer aus $provider';
  }

  @override
  String get applyResult => 'Übernehmen';

  @override
  String get sent => 'Gesendet.';

  @override
  String get recipient => 'Empfänger (E-Mail)';

  @override
  String get shelves => 'Regale';

  @override
  String get newShelf => 'Neues Regal';

  @override
  String get shelfName => 'Name des Regals';

  @override
  String get smartShelf => 'Intelligentes Regal';

  @override
  String bookCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bücher',
      one: '1 Buch',
      zero: 'Keine Bücher',
    );
    return '$_temp0';
  }

  @override
  String get noShelves => 'Noch keine Regale.';

  @override
  String deleteShelfConfirm(String name) {
    return 'Regal „$name“ löschen? Die Bücher bleiben erhalten.';
  }

  @override
  String missingTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bücher nicht mehr vorhanden',
      one: '1 Buch nicht mehr vorhanden',
    );
    return '$_temp0';
  }

  @override
  String get missingBody =>
      'Die Dateien wurden beim letzten Scan nicht gefunden. Lesefortschritt, Regale und Metadaten bleiben erhalten, bis du entscheidest. Taucht eine Datei wieder auf, ist das Buch automatisch zurück.';

  @override
  String get ignore => 'Ignorieren';

  @override
  String get deleteAll => 'Alle löschen';

  @override
  String get showList => 'Liste anzeigen';

  @override
  String get hideList => 'Liste ausblenden';

  @override
  String deleteMissingConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge endgültig löschen?',
      one: '1 Eintrag endgültig löschen?',
    );
    return '$_temp0 Lesefortschritt und Notizen dazu gehen verloren. Die Dateien selbst sind davon nicht betroffen.';
  }

  @override
  String get libraries => 'Bibliotheken';

  @override
  String get addLibrary => 'Bibliothek hinzufügen';

  @override
  String get folder => 'Ordner';

  @override
  String get books => 'Bücher';

  @override
  String get status => 'Status';

  @override
  String get scanNow => 'Neu scannen';

  @override
  String get scanning => 'Scan läuft';

  @override
  String get ready => 'Bereit';

  @override
  String deleteLibraryConfirm(String name) {
    return 'Bibliothek „$name“ entfernen? Die Dateien bleiben erhalten.';
  }

  @override
  String get users => 'Benutzer';

  @override
  String get addUser => 'Benutzer anlegen';

  @override
  String get isAdmin => 'Admin';

  @override
  String get canUpload => 'Darf hochladen';

  @override
  String get canEdit => 'Darf Metadaten bearbeiten';

  @override
  String get libraryAccess => 'Sichtbare Bibliotheken';

  @override
  String deleteUserConfirm(String name) {
    return 'Benutzer „$name“ löschen?';
  }

  @override
  String get server => 'Server';

  @override
  String libraryStats(int authors, int books, int series) {
    return '$books Bücher · $authors Autoren · $series Reihen';
  }

  @override
  String get appearance => 'Darstellung';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Hell';

  @override
  String get themeDark => 'Dunkel';

  @override
  String get themeOled => 'OLED';

  @override
  String get languageSetting => 'Sprache';

  @override
  String get languageSystem => 'Wie das Gerät';

  @override
  String get changePassword => 'Passwort ändern';

  @override
  String get currentPassword => 'Aktuelles Passwort';

  @override
  String get newPassword => 'Neues Passwort';

  @override
  String get devicePassword => 'Gerätepasswort';

  @override
  String get devicePasswordHint =>
      'Für OPDS-Apps und KOReader. Getrennt vom Anmeldepasswort, damit dieses nie auf dem E-Reader liegt.';

  @override
  String get devicePasswordSet => 'Eingerichtet';

  @override
  String get devicePasswordNotSet => 'Nicht eingerichtet';

  @override
  String get setDevicePassword => 'Gerätepasswort festlegen';

  @override
  String get removeDevicePassword => 'Gerätepasswort entfernen';

  @override
  String get logout => 'Abmelden';

  @override
  String appVersion(String version) {
    return 'Cartarium $version';
  }

  @override
  String serverVersion(String version) {
    return 'Server $version';
  }

  @override
  String get licenses => 'Lizenzen';

  @override
  String get admin => 'Admin';

  @override
  String get user => 'Benutzer';

  @override
  String get pages => 'Seiten';

  @override
  String get addSession => 'Lesesitzung nachtragen';

  @override
  String get sessionMinutes => 'Dauer in Minuten';

  @override
  String get uploadNewVersion => 'Neue Version hochladen';

  @override
  String get uploadNewVersionHint =>
      'Ersetzt die Datei. Lesefortschritt, Regale und bearbeitete Metadaten bleiben erhalten.';

  @override
  String get tags => 'Genres';

  @override
  String get mainSeries => 'Hauptreihe';

  @override
  String get addSeries => 'Weitere Reihe';

  @override
  String get newCoverSelected => 'Neues Cover wird übernommen';

  @override
  String get usersHint => 'Konten, Rechte, sichtbare Bibliotheken';

  @override
  String get noDuplicates => 'Keine Doppelten gefunden.';

  @override
  String get duplicateIsbn => 'Gleiche ISBN';

  @override
  String get duplicateTitle => 'Gleicher Titel und Autor';

  @override
  String get settingPublicUrl => 'Öffentliche Adresse (für OIDC)';

  @override
  String get settingInbox => 'Eingangsordner';

  @override
  String get settingNaming => 'Benennungsmuster';

  @override
  String get settingSmtpUser => 'SMTP-Benutzer';

  @override
  String get settingSmtpPassword => 'SMTP-Passwort';

  @override
  String get settingSmtpFrom => 'Absender';

  @override
  String get settingOidcLabel => 'Beschriftung des Anmeldeknopfs';

  @override
  String get passwordKeepHint => 'Leer lassen, um es nicht zu ändern';

  @override
  String get homeLibraries => 'Auf der Startseite';

  @override
  String get security => 'Sicherheit';

  @override
  String get peek => 'Reinschauen';

  @override
  String get peekHint => 'Fortschritt wird nicht gespeichert';

  @override
  String get contents => 'Inhalt';

  @override
  String get readerNoFile => 'Für dieses Buch gibt es keine lesbare Datei.';

  @override
  String get readerFailed => 'Das Buch konnte nicht geöffnet werden.';

  @override
  String track(int n) {
    return 'Teil $n';
  }

  @override
  String get tracks => 'Teile';

  @override
  String get speed => 'Geschwindigkeit';

  @override
  String get sleepTimer => 'Schlaftimer';

  @override
  String sleepMinutes(int n) {
    return '$n min';
  }

  @override
  String get sleepEndOfTrack => 'Ende des Kapitels';

  @override
  String get sleepOff => 'Timer aus';

  @override
  String get sleepStopped => 'Der Schlaftimer hat die Wiedergabe angehalten.';

  @override
  String get back30 => '30 Sekunden zurück';

  @override
  String get forward30 => '30 Sekunden vor';

  @override
  String get previousTrack => 'Voriger Teil';

  @override
  String get nextTrack => 'Nächster Teil';

  @override
  String get play => 'Abspielen';

  @override
  String get pause => 'Pause';

  @override
  String get playerFailed => 'Das Hörbuch konnte nicht abgespielt werden.';

  @override
  String get saveOffline => 'Offline speichern';

  @override
  String get savedOffline => 'Offline gespeichert';

  @override
  String removeOfflineQuestion(String title) {
    return 'Offline-Kopie von „$title“ entfernen?';
  }

  @override
  String get remove => 'Entfernen';

  @override
  String get offlineBooks => 'Offline gespeicherte Bücher';

  @override
  String get offlineTitle => 'Offline';

  @override
  String get offlineBanner =>
      'Der Server ist nicht erreichbar. Du siehst deine offline gespeicherten Bücher; der Lesestand wird beim nächsten Kontakt übertragen.';

  @override
  String get reconnect => 'Erneut verbinden';

  @override
  String get offlineEmpty =>
      'Noch keine Bücher offline gespeichert. Auf der Seite eines Buches „Offline speichern“ wählen.';

  @override
  String offlineSize(int count, String size) {
    return '$count Bücher · $size auf diesem Gerät';
  }

  @override
  String logoutOffline(int count) {
    return 'Beim Abmelden werden auch die $count offline gespeicherten Bücher von diesem Gerät gelöscht.';
  }

  @override
  String get settingOfflineDays =>
      'Offline-Bücher löschen nach … Tagen ohne Serverkontakt (0 = nie)';

  @override
  String get syncAppearance => 'Darstellung auf allen Geräten synchronisieren';

  @override
  String get syncLanguage => 'Sprache auf allen Geräten synchronisieren';

  @override
  String get markHeard => 'Als gehört markieren';

  @override
  String get markUnheard => 'Als ungehört markieren';

  @override
  String get addListenSession => 'Hörsitzung nachtragen';

  @override
  String get sortAuthor => 'Autor';

  @override
  String get sortPublished => 'Erscheinungsdatum';

  @override
  String get sortRecent => 'Zuletzt gelesen';

  @override
  String get sortProgress => 'Lesefortschritt';

  @override
  String get sortRating => 'Bewertung';

  @override
  String get sortLength => 'Länge';

  @override
  String get reverseOrder => 'Reihenfolge umkehren';

  @override
  String get navSeries => 'Reihen';

  @override
  String get navAuthors => 'Autoren';

  @override
  String get searchCatalogHint => 'Namen suchen …';

  @override
  String get contentSection => 'Inhalte';

  @override
  String get sendTestMail => 'Test-Mail senden';

  @override
  String get testMailSent => 'Test-Mail verschickt. Schau in dein Postfach.';

  @override
  String get hideEbooks => 'E-Books ausblenden';

  @override
  String get hideComics => 'Comics ausblenden';

  @override
  String get hideAudiobooks => 'Hörbücher ausblenden';

  @override
  String get hideKindsLast =>
      'Eine Art bleibt immer sichtbar. PDFs zählen zu den E-Books.';

  @override
  String get expandLibraries => 'Bibliotheken zeigen';

  @override
  String get collapseLibraries => 'Bibliotheken ausblenden';

  @override
  String get searchInBook => 'Im Buch suchen';

  @override
  String searchHits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Treffer',
      one: '1 Treffer',
      zero: 'Keine Treffer',
    );
    return '$_temp0';
  }

  @override
  String get addBookmark => 'Lesezeichen setzen';

  @override
  String get removeBookmark => 'Lesezeichen entfernen';

  @override
  String get notesAndBookmarks => 'Lesezeichen und Notizen';

  @override
  String get readerSettings => 'Lese-Einstellungen';

  @override
  String get previousPage => 'Vorige Seite';

  @override
  String get nextPage => 'Nächste Seite';

  @override
  String get highlight => 'Markieren';

  @override
  String get addNote => 'Notiz';

  @override
  String get noNotesYet =>
      'Noch keine Lesezeichen oder Markierungen. Text markieren, um eine Stelle hervorzuheben.';

  @override
  String get bookmarks => 'Lesezeichen';

  @override
  String get highlightsAndNotes => 'Markierungen und Notizen';

  @override
  String get note => 'Notiz';

  @override
  String get pageTurn => 'Umblättern';

  @override
  String get pageTurnBoth => 'Tippen und Wischen';

  @override
  String get pageTurnTap => 'Nur Tippen';

  @override
  String get pageTurnSwipe => 'Nur Wischen';

  @override
  String get readerTheme => 'Farben';

  @override
  String get themeApp => 'Wie App';

  @override
  String get themeSepia => 'Sepia';

  @override
  String get themeGray => 'Grau';

  @override
  String get themeBlack => 'Schwarz';

  @override
  String get layout => 'Anordnung';

  @override
  String get layoutPages => 'Seiten';

  @override
  String get layoutScroll => 'Fließtext';

  @override
  String get fontSizeLabel => 'Schriftgröße';

  @override
  String get fontLabel => 'Schrift';

  @override
  String get fontBook => 'Wie im Buch';

  @override
  String get fontSerif => 'Serifen';

  @override
  String get fontSans => 'Ohne Serifen';

  @override
  String get lineHeightLabel => 'Zeilenabstand';

  @override
  String get pageWidth => 'Textbreite';

  @override
  String get widthNarrow => 'Schmal';

  @override
  String get widthMedium => 'Mittel';

  @override
  String get widthWide => 'Breit';

  @override
  String get justify => 'Blocksatz';

  @override
  String get hyphenate => 'Silbentrennung';

  @override
  String get chapters => 'Kapitel';

  @override
  String get bookmarkAdded => 'Lesezeichen gesetzt';

  @override
  String get noBookmarksYet => 'Noch keine Lesezeichen.';

  @override
  String get pickFoldersHint =>
      'Ordner anhaken, die eine eigene Bibliothek werden sollen. Mit dem Pfeil geht es in Unterordner.';

  @override
  String get folderUp => 'Eine Ebene höher';

  @override
  String get openFolder => 'Ordner öffnen';

  @override
  String get noSubfolders => 'Keine Unterordner';

  @override
  String newLibraries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count neue Bibliotheken – Namen:',
      one: '1 neue Bibliothek – Name:',
    );
    return '$_temp0';
  }

  @override
  String get enterPath => 'Pfad eingeben';

  @override
  String get path => 'Pfad';

  @override
  String get err_books_root_missing =>
      'Der Bücherordner des Servers wurde nicht gefunden. Pfad bitte von Hand eingeben.';

  @override
  String get err_path_outside_books =>
      'Dieser Ordner liegt außerhalb des Bücherordners.';

  @override
  String get inbox => 'Eingang';

  @override
  String get inboxHint =>
      'Neue Dateien hochladen, Metadaten suchen und übernehmen';

  @override
  String get uploadToInbox => 'Dateien hochladen';

  @override
  String get inboxEmpty => 'Der Eingang ist leer.';

  @override
  String get importInto => 'In welche Bibliothek?';

  @override
  String get importToLibrary => 'Übernehmen';

  @override
  String imported(String library) {
    return 'In „$library“ übernommen';
  }

  @override
  String importAs(String title) {
    return 'Wird übernommen als: $title';
  }

  @override
  String deleteInboxItem(String path) {
    return '„$path“ endgültig aus dem Eingang löschen?';
  }

  @override
  String uploaded(String name) {
    return '„$name“ hochgeladen';
  }

  @override
  String get err_inbox_not_configured =>
      'Es ist kein Eingangsordner eingestellt (Server-Einstellungen).';

  @override
  String get err_inbox_item_not_found =>
      'Dieser Eintrag ist nicht mehr im Eingang.';

  @override
  String get err_import_failed => 'Die Datei konnte nicht verschoben werden.';

  @override
  String get err_upload_failed => 'Das Hochladen ist fehlgeschlagen.';

  @override
  String get err_library_not_found => 'Die Bibliothek gibt es nicht mehr.';

  @override
  String get settingsGeneral => 'Allgemein';

  @override
  String get settingsGeneralHint =>
      'Adresse des Servers und Regeln für offline gespeicherte Bücher.';

  @override
  String get settingsInboxNaming => 'Eingang und Benennung';

  @override
  String get settingsInboxHint =>
      'Wohin neue Dateien kommen und wie sie abgelegt werden.';

  @override
  String get settingsEmail => 'E-Mail';

  @override
  String get settingsEmailHint =>
      'Damit verschickt Cartarium Bücher an E-Reader.';

  @override
  String get settingsLogin => 'Anmeldedienst';

  @override
  String get settingsLoginHint =>
      'Anmelden über OIDC, z. B. Authentik oder Authelia.';

  @override
  String get statusConfigured => 'eingerichtet';

  @override
  String get statusOff => 'aus';

  @override
  String get statusOpen => 'offen';

  @override
  String get unsavedTitle => 'Änderungen speichern?';

  @override
  String unsavedText(String section) {
    return 'Die Änderungen unter „$section“ sind noch nicht gespeichert.';
  }

  @override
  String get discard => 'Verwerfen';

  @override
  String get saveAndContinue => 'Speichern und weiter';

  @override
  String get unsavedChanges => 'Ungespeicherte Änderungen';

  @override
  String get readingSection => 'Lesen';

  @override
  String get readerSettingsHint =>
      'Schrift, Größe, Farben, Blättern – gilt für alle Bücher';

  @override
  String get bookCache => 'Zwischenspeicher';

  @override
  String bookCacheUsed(String size) {
    return 'Zuletzt gelesene Bücher, belegt: $size';
  }

  @override
  String get cacheOff => 'Aus';

  @override
  String get clearCache => 'Zwischenspeicher leeren';

  @override
  String get readerPerBook => 'Nur für dieses Buch';

  @override
  String get readerPerBookOn => 'Dieses Buch hat eigene Einstellungen';

  @override
  String get readerPerBookOff => 'Es gelten die Einstellungen für alle Bücher';

  @override
  String get zoomLabel => 'Zoom (PDF und Comics)';

  @override
  String get zoomFitPage => 'Ganze Seite';

  @override
  String get zoomFitWidth => 'Seitenbreite';

  @override
  String get spreadLabel => 'Doppelseiten';

  @override
  String get spreadHint => 'Im Querformat zwei Seiten nebeneinander';

  @override
  String get stripLabel => 'Comics als Long-Strip';

  @override
  String get stripHint => 'Alle Seiten untereinander, zum Scrollen (Webtoon)';

  @override
  String get ownFonts => 'Eigene Schriften';

  @override
  String get uploadFont => 'Schrift hochladen';

  @override
  String get noFonts =>
      'Noch keine eigenen Schriften. Lade TTF-, OTF- oder WOFF-Dateien hoch.';

  @override
  String deleteFontConfirm(String name) {
    return 'Schrift „$name“ löschen?';
  }

  @override
  String get err_unsupported_font =>
      'Das ist keine unterstützte Schriftdatei (TTF, OTF, WOFF, WOFF2).';

  @override
  String get err_font_not_found => 'Diese Schrift gibt es nicht mehr.';

  @override
  String get groupPersonal => 'Persönlich';

  @override
  String get groupLibrary => 'Bibliothek';

  @override
  String get groupServer => 'Server';

  @override
  String get sectionAccount => 'Konto';

  @override
  String get sectionAccountHint => 'Passwort, Gerätepasswort, Abmelden';

  @override
  String get sectionView => 'Ansicht';

  @override
  String get sectionViewHint => 'Darstellung, Sprache, Inhalte, Startseite';

  @override
  String get sectionDevice => 'Dieses Gerät';

  @override
  String get sectionDeviceHint =>
      'Zwischenspeicher und offline gespeicherte Bücher';

  @override
  String get sectionLibrariesHint => 'Ordner, Einlesen, neue Bibliotheken';

  @override
  String get sectionDuplicates => 'Doppelte & Fehlende';

  @override
  String get sectionDuplicatesHint => 'Gleiche Bücher und Bücher ohne Datei';

  @override
  String get sectionMetadata => 'Metadaten & Benennung';

  @override
  String get sectionConnections => 'Verbindungen';

  @override
  String get sectionConnectionsHint => 'E-Mail und Anmeldedienst';

  @override
  String get sectionTasks => 'Aufgaben & Protokoll';

  @override
  String get sectionTasksHint => 'Laufende Scans und wer was geändert hat';

  @override
  String get sectionAbout => 'Über';

  @override
  String get sectionAboutHint => 'Version und Lizenzen';

  @override
  String get deviceWebHint =>
      'Im Browser speichert Cartarium keine Bücher auf dem Gerät. Zwischenspeicher und Offline-Bücher gibt es in der App.';

  @override
  String get runningTasks => 'Laufende Aufgaben';

  @override
  String get noRunningTasks => 'Gerade läuft nichts';

  @override
  String scanningLibraries(String names) {
    return 'Wird eingelesen: $names';
  }

  @override
  String get auditLog => 'Protokoll';

  @override
  String get auditEmpty => 'Noch keine Einträge';

  @override
  String get loadMore => 'Mehr laden';

  @override
  String get auditBookDelete => 'Buch gelöscht';

  @override
  String get auditFileReplaced => 'Datei ersetzt';

  @override
  String get auditInboxDelete => 'Aus Eingang gelöscht';

  @override
  String get auditInboxImport => 'Aus Eingang übernommen';

  @override
  String get auditMetadataEdit => 'Metadaten geändert';

  @override
  String get auditMissingIgnored => 'Fehlende Bücher ignoriert';

  @override
  String get auditOidcUser => 'Benutzer über Anmeldedienst angelegt';

  @override
  String get auditSettings => 'Einstellungen geändert';

  @override
  String get auditUpload => 'Hochgeladen';

  @override
  String get sectionBackups => 'Sicherungen';

  @override
  String get sectionBackupsHint => 'Automatisch nachts und nach Änderungen';

  @override
  String get backupsIntro =>
      'Gesichert werden Benutzer, Einstellungen, Lesestände, Notizen und Regale. Die Bücher selbst liegen in deinen Bibliotheksordnern. Von jeder Art bleiben die letzten 7 Sicherungen.';

  @override
  String get backupNow => 'Jetzt sichern';

  @override
  String get backupCreated => 'Sicherung angelegt';

  @override
  String get backupsEmpty => 'Noch keine Sicherungen';

  @override
  String get backupRestore => 'Zurückspielen';

  @override
  String get backupRestoreConfirm =>
      'Diese Sicherung beim nächsten Neustart des Servers zurückspielen? Alles, was seitdem geändert wurde, geht verloren. Der jetzige Stand wird vorher noch einmal gesichert.';

  @override
  String get backupRestoreStaged =>
      'Vorgemerkt – wird beim nächsten Neustart des Servers eingespielt';

  @override
  String get backupRestorePending =>
      'Eine Sicherung wird beim nächsten Neustart des Servers zurückgespielt.';

  @override
  String get backupRestoreCancelled => 'Zurückspielen abgebrochen';

  @override
  String get backupNightly => 'Nächtlich';

  @override
  String get backupChange => 'Nach Änderung';

  @override
  String get backupManual => 'Von Hand';

  @override
  String get backupBeforeRestore => 'Vor dem Zurückspielen';

  @override
  String get auditBackupCreated => 'Sicherung angelegt';

  @override
  String get auditBackupRestore => 'Zurückspielen vorgemerkt';

  @override
  String get auditBackupCancel => 'Zurückspielen abgebrochen';

  @override
  String get err_backup_not_found => 'Diese Sicherung gibt es nicht mehr.';

  @override
  String get stopPlayback => 'Wiedergabe beenden';

  @override
  String get sectionNames => 'Autoren, Reihen & Genres';

  @override
  String get sectionNamesHint => 'Umbenennen und Doppelte zusammenführen';

  @override
  String get renameName => 'Umbenennen';

  @override
  String get renameNameHint => 'Neuer Name';

  @override
  String get renamed => 'Umbenannt';

  @override
  String get namesSearch => 'Suchen …';

  @override
  String get namesIntro =>
      'Gibt es den neuen Namen schon, werden beide zusammengeführt. Umbenannte Genres merkt sich der Server auch für Bücher, die später dazukommen.';

  @override
  String get err_invalid_name =>
      'Bitte einen Namen eingeben (höchstens 200 Zeichen).';

  @override
  String get err_name_not_found => 'Diesen Eintrag gibt es nicht mehr.';

  @override
  String get auditNameRenamed => 'Umbenannt';

  @override
  String get tabHistory => 'Verlauf';

  @override
  String moreFromSeries(String series) {
    return 'Mehr aus „$series“';
  }

  @override
  String get similarBooks => 'Ähnliche Bücher';

  @override
  String get deleteBook => 'Buch löschen';

  @override
  String deleteBookConfirm(String title) {
    return '„$title“ samt Datei endgültig vom Server löschen? Das lässt sich nicht rückgängig machen.';
  }

  @override
  String get bookDeleted => 'Buch gelöscht';

  @override
  String get yourRating => 'Deine Bewertung';

  @override
  String stars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Sterne',
      one: '1 Stern',
    );
    return '$_temp0';
  }

  @override
  String get noSessions =>
      'Noch keine Sitzungen. Sitzungen ab einer Minute werden beim Lesen und Hören automatisch gespeichert.';

  @override
  String sessionsTotal(int count, String time) {
    return '$count Sitzungen · zusammen $time';
  }

  @override
  String get err_delete_failed =>
      'Die Datei ließ sich nicht löschen. Bitte die Rechte des Bücherordners prüfen.';

  @override
  String get notebook => 'Notizbuch';

  @override
  String get notebookHint => 'Alle Markierungen, Notizen und Lesezeichen';

  @override
  String get notebookEmpty =>
      'Noch keine Markierungen oder Notizen. Markiere im Leser eine Textstelle, dann erscheint sie hier.';

  @override
  String get exportMarkdown => 'Als Markdown herunterladen';

  @override
  String get filters => 'Filter';

  @override
  String get statusUnread => 'Ungelesen';

  @override
  String get statusReading => 'Am Lesen';

  @override
  String get statusRead => 'Gelesen';

  @override
  String get addTag => 'Genre hinzufügen';

  @override
  String get tagsAll => 'Alle müssen passen';

  @override
  String get tagsAny => 'Eins reicht';

  @override
  String get publishedBetween => 'Erschienen';

  @override
  String get yearFrom => 'Ab Jahr';

  @override
  String get yearTo => 'Bis Jahr';

  @override
  String get ratingAtLeast => 'Eigene Bewertung mindestens';

  @override
  String get resetFilters => 'Zurücksetzen';

  @override
  String get apply => 'Anwenden';

  @override
  String get viewOptions => 'Ansicht anpassen';

  @override
  String get cardSize => 'Kartengröße';

  @override
  String get cardSmall => 'Klein';

  @override
  String get cardMedium => 'Mittel';

  @override
  String get cardLarge => 'Groß';

  @override
  String get collapseSeries => 'Reihen zusammenfassen';

  @override
  String get seriesNumberOnCover => 'Reihennummer auf dem Cover';

  @override
  String get randomBook => 'Zufälliges Buch';

  @override
  String seriesVolumes(int count) {
    return '$count Bände';
  }

  @override
  String get continueListening => 'Weiterhören';

  @override
  String get recentlyFinished => 'Zuletzt beendet';

  @override
  String get randomPicks => 'Zufällig entdeckt';

  @override
  String get customizeHome => 'Startseite anpassen';

  @override
  String get customizeHomeHint =>
      'Ein- und ausschalten, was auf der Startseite steht, und zum Ordnen ziehen. Gilt auf allen Geräten.';

  @override
  String homeLibraryRow(String name) {
    return 'Neu in „$name“';
  }

  @override
  String homeShelfRow(String name) {
    return 'Regal „$name“';
  }

  @override
  String get wishlist => 'Merkliste';

  @override
  String get wishlistHint => 'Bücher, die du noch lesen möchtest';

  @override
  String get addToWishlist => 'Merken';

  @override
  String get onWishlist => 'Gemerkt';

  @override
  String get wishlistAdded => 'Auf die Merkliste gesetzt';

  @override
  String get wishlistRemoved => 'Von der Merkliste genommen';

  @override
  String get fieldLocked => 'Gesperrt – Scan und Abgleich ändern das nicht';

  @override
  String get fieldLockedByEdit =>
      'Von Hand geändert – wird beim Speichern gesperrt';

  @override
  String get fieldUnlocked => 'Sperren';

  @override
  String get lockAll => 'Alle sperren';

  @override
  String get unlockAll => 'Alle entsperren';

  @override
  String get locks => 'Schlösser';

  @override
  String lockAllConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle Angaben der $count Bücher sperren?',
      one: 'Alle Angaben dieses Buchs sperren?',
    );
    return '$_temp0 Scan und Abgleich ändern dann nichts mehr daran.';
  }

  @override
  String unlockAllConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle Schlösser der $count Bücher öffnen?',
      one: 'Alle Schlösser dieses Buchs öffnen?',
    );
    return '$_temp0 Scan und Abgleich dürfen die Angaben dann wieder ändern.';
  }

  @override
  String get locksAlreadySo => 'Bei allen Büchern ist das schon so.';

  @override
  String get rereadLibrary => 'Neu aus den Dateien einlesen';

  @override
  String rereadLibraryConfirm(String name) {
    return 'Alle Metadaten der Bibliothek „$name“ neu aus den Dateien einlesen?\n\nDabei werden alle Schlösser dieser Bibliothek entfernt. Was in den Dateien steht, ersetzt die Angaben in Cartarium, auch von Hand Eingetragenes. Was nur in Cartarium steht, bleibt.';
  }

  @override
  String get rereadLibraryAction => 'Neu einlesen';

  @override
  String get coverLock => 'Cover';

  @override
  String get lockHint =>
      'Was du von Hand änderst, wird beim Speichern gesperrt (Schloss). Gesperrtes ändern weder der Scan noch der Abgleich.';

  @override
  String get applyMetadata => 'Angaben übernehmen';

  @override
  String get applyAll => 'Alle';

  @override
  String get applyMissing => 'Nur fehlende';

  @override
  String get cover => 'Cover';

  @override
  String get err_provider_disabled => 'Diese Metadatenquelle ist abgeschaltet.';

  @override
  String get err_provider_not_configured =>
      'Für diese Metadatenquelle fehlt der Schlüssel in den Server-Einstellungen.';

  @override
  String get autoReadSection => 'Automatisch als gelesen markieren';

  @override
  String autoReadAt(int percent) {
    return 'E-Books und Comics ab $percent %';
  }

  @override
  String autoHeardAt(int percent) {
    return 'Hörbücher ab $percent %';
  }

  @override
  String get settingsSources => 'Metadatenquellen';

  @override
  String get settingsSourcesHint =>
      'Welche Quellen bei „Metadaten suchen“ zur Wahl stehen. Open Library, Deutsche Nationalbibliothek und Audible brauchen keinen Schlüssel. Hardcover und Comic Vine brauchen einen kostenlosen Schlüssel von der jeweiligen Website; für Google Books ist er freiwillig, ohne findet Google aber oft nichts.';

  @override
  String get settingHardcover => 'Hardcover-Token (hardcover.app/account/api)';

  @override
  String get settingComicVine =>
      'Comic-Vine-Schlüssel (comicvine.gamespot.com/api)';

  @override
  String get settingGoogleKey => 'Google-Books-Schlüssel (freiwillig)';

  @override
  String get statistics => 'Statistik';

  @override
  String get statisticsHint =>
      'Lesezeit, beendete Bücher, Zahlen der Bibliothek';

  @override
  String get statsYou => 'Du';

  @override
  String get statsTime => 'Lese- und Hörzeit';

  @override
  String get statsSessions => 'Sitzungen';

  @override
  String get statsFinished => 'Beendet';

  @override
  String get statsInProgress => 'Angefangen';

  @override
  String get statsLast30 => 'Letzte 30 Tage';

  @override
  String get statsLibrary => 'Bibliothek';

  @override
  String get statsBooks => 'Bücher gesamt';

  @override
  String get statsSize => 'Speicherplatz';

  @override
  String get statsListening => 'Hörbücher gesamt';

  @override
  String get blockedTags => 'Gesperrte Genres';

  @override
  String get blockedTagsHint =>
      'Kommagetrennt, z. B. „Horror, Erotik“. Bücher mit diesen Genres sieht der Benutzer nicht.';

  @override
  String get ownEmail => 'E-Mail-Adresse';

  @override
  String get ownEmailHint =>
      'Nicht hinterlegt – Vorschlag beim Senden an den eReader';

  @override
  String get err_invalid_email => 'Bitte eine gültige E-Mail-Adresse eingeben.';

  @override
  String get settingMaxUpload =>
      'Größte Datei beim Hochladen in MB (leer = 2048)';

  @override
  String get orderNavigation => 'Menü anpassen';

  @override
  String statusNew(int count) {
    return '$count neu';
  }

  @override
  String statusMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fehlen',
      one: '1 fehlt',
    );
    return '$_temp0';
  }

  @override
  String get statusRestorePending => 'Neustart nötig';

  @override
  String get err_network_not_allowed =>
      'Der Server nimmt nur Anmeldungen aus dem Heimnetz oder per VPN an.';

  @override
  String get readerLoading => 'Buch wird geladen';

  @override
  String readerLoaded(String received, String total) {
    return '$received von $total';
  }

  @override
  String get pdfStripLabel => 'PDFs senkrecht scrollen';

  @override
  String get pdfStripHint =>
      'Alle Seiten untereinander statt seitenweise blättern';

  @override
  String libraryOverlapItem(String folder, String library) {
    return '„$folder“ überschneidet sich mit „$library“';
  }

  @override
  String libraryOverlapConfirm(String list) {
    return 'Bücher in diesen Ordnern würden doppelt eingelesen, weil ein Ordner im anderen liegt:\n\n$list\n\nTrotzdem anlegen?';
  }

  @override
  String get libraryOverlapAction => 'Trotzdem anlegen';

  @override
  String libraryOverlapCard(String library) {
    return 'Überschneidet sich mit „$library“: Bücher erscheinen doppelt';
  }

  @override
  String get scanWaiting => 'Wartet';

  @override
  String get matchTitle => 'Online abgleichen';

  @override
  String get matchByTitle => 'Titel + Autor';

  @override
  String matchSourceNoKey(String name) {
    return '$name · Schlüssel fehlt';
  }

  @override
  String get matchNoSources =>
      'Keine Metadatenquelle eingerichtet oder ausgewählt.';

  @override
  String matchSummary(int hits, int sources, int merged) {
    return '$hits Treffer aus $sources Quellen, $merged doppelte zusammengefasst';
  }

  @override
  String get back => 'Zurück';

  @override
  String get previous => 'Vorheriger';

  @override
  String get next => 'Nächster';

  @override
  String matchHitOf(int n, int total) {
    return 'Treffer $n von $total';
  }

  @override
  String matchApplyFields(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Felder übernehmen',
      one: '1 Feld übernehmen',
    );
    return '$_temp0';
  }

  @override
  String matchScore(int score) {
    return 'passt zu $score Prozent';
  }

  @override
  String get matchBest => 'Bester Treffer';

  @override
  String matchFillsEmpty(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'füllt $count leere Felder',
      one: 'füllt 1 leeres Feld',
    );
    return '$_temp0';
  }

  @override
  String get matchCompare => 'Vergleichen';

  @override
  String matchEditions(int count) {
    return '$count Ausgaben zusammengefasst';
  }

  @override
  String get fieldMissing => 'fehlt';

  @override
  String get matchSame => 'gleich';

  @override
  String get matchNow => 'Jetzt';

  @override
  String get matchNewCover => 'Neues Cover';

  @override
  String get matchLocked => 'gesperrt';

  @override
  String get navMetadata => 'Metadaten';

  @override
  String get metadataEditorHint =>
      'Angaben vieler Bücher prüfen und bearbeiten: suchen, filtern, anhaken, gemeinsam ändern';

  @override
  String get metadataAllLibraries => 'Alle Bibliotheken';

  @override
  String metadataMissing(String field) {
    return 'Fehlt: $field';
  }

  @override
  String metadataOnlySelection(int count) {
    return '$count aus der Bibliothek';
  }

  @override
  String metadataCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bücher',
      one: '1 Buch',
    );
    return '$_temp0';
  }

  @override
  String metadataCountMore(int count) {
    return '$count Bücher geladen, weitere vorhanden';
  }

  @override
  String selectedCount(int count) {
    return '$count ausgewählt';
  }

  @override
  String get selectAllResults => 'Alle Treffer auswählen';

  @override
  String get selectAll => 'Alle auswählen';

  @override
  String get clearSelection => 'Auswahl aufheben';

  @override
  String get select => 'Auswählen';

  @override
  String get openInMetadata => 'In Metadaten öffnen';

  @override
  String get seriesIndexShort => 'Nr.';

  @override
  String metadataBookOf(int n, int total) {
    return 'Buch $n von $total';
  }

  @override
  String get metadataDetails => 'Angaben';

  @override
  String get matchTab => 'Abgleich';

  @override
  String bulkTitle(int count) {
    return '$count Bücher bearbeiten';
  }

  @override
  String get bulkHint =>
      'Geändert wird nur, was du in einem Feld änderst – bei allen ausgewählten Büchern.';

  @override
  String get bulkFields => 'Felder';

  @override
  String get replaceTab => 'Suchen und ersetzen';

  @override
  String get numbersSequential => 'Fortlaufend';

  @override
  String get numbersFrom => 'ab';

  @override
  String get numbersClear => 'Nummer entfernen';

  @override
  String get numbersOrderHint => 'in der Reihenfolge der Tabelle';

  @override
  String get tagsAdd => 'Hinzufügen';

  @override
  String get tagsRemove => 'Entfernen';

  @override
  String get tagsReplace => 'Ersetzen';

  @override
  String get tagsReplaceFrom => 'Diese Genres …';

  @override
  String get tagsReplaceTo => '… ersetzen durch';

  @override
  String get bulkLockHint =>
      'Was du hier änderst, wird gesperrt: Scan und Abgleich lassen es stehen.';

  @override
  String get preview => 'Vorschau';

  @override
  String get previewTitle => 'Änderungen prüfen';

  @override
  String get previewNothing =>
      'Nichts zu ändern: die Bücher haben diese Angaben schon.';

  @override
  String previewSummary(int changed, int same) {
    String _temp0 = intl.Intl.pluralLogic(
      changed,
      locale: localeName,
      other: '$changed Bücher werden geändert',
      one: '1 Buch wird geändert',
    );
    return '$_temp0, $same bleiben gleich.';
  }

  @override
  String previewApply(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bücher ändern',
      one: '1 Buch ändern',
    );
    return '$_temp0';
  }

  @override
  String saving(int n, int total) {
    return 'Speichere $n von $total …';
  }

  @override
  String savedBooks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bücher gespeichert',
      one: '1 Buch gespeichert',
    );
    return '$_temp0';
  }

  @override
  String get replaceField => 'Feld';

  @override
  String get replaceFind => 'Suchen nach';

  @override
  String get replaceWith => 'Ersetzen durch';

  @override
  String get replaceWhole => 'Ganzer Eintrag muss passen';

  @override
  String get replaceCase => 'Groß- und Kleinschreibung beachten';

  @override
  String get replaceNoMatch => 'Trifft auf keines der ausgewählten Bücher zu.';

  @override
  String replaceMatches(int count, int total, String example) {
    return 'Trifft $count von $total Büchern, z. B. „$example“';
  }

  @override
  String bulkMatchHint(int score) {
    return 'Pro Buch wird der beste Treffer aller Quellen gesucht. Ab $score % ist er vorausgewählt; unsichere prüfst du selbst.';
  }

  @override
  String bulkMatchLimit(int max, int total) {
    return 'Online-Abgleich für die ersten $max von $total Büchern.';
  }

  @override
  String get bulkMatchOnlyEmpty => 'Nur leere Felder füllen';

  @override
  String get bulkMatchReplaceCover => 'Vorhandene Cover ersetzen';

  @override
  String bulkMatchStart(int count) {
    return '$count Bücher online abgleichen';
  }

  @override
  String bulkMatchRunning(int n, int total) {
    return '$n von $total gesucht';
  }

  @override
  String bulkMatchApply(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bücher aktualisieren',
      one: '1 Buch aktualisieren',
    );
    return '$_temp0';
  }

  @override
  String bulkMatchFills(String fields) {
    return 'füllt: $fields';
  }

  @override
  String get matchCheck => 'Prüfen';

  @override
  String get matchSearch => 'Suchen';

  @override
  String get coverPresent => 'vorhanden';

  @override
  String unsavedFields(String title, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sind $count Felder',
      one: 'ist 1 Feld',
    );
    return 'An „$title“ $_temp0 geändert. Speichern oder verwerfen?';
  }

  @override
  String fieldsChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Felder geändert',
      one: '1 Feld geändert',
    );
    return '$_temp0';
  }

  @override
  String matchSourceFailed(String name) {
    return '$name · nicht erreichbar';
  }

  @override
  String get coverEnlarge => 'Vergrößern';

  @override
  String get settingsWriteFiles => 'In Dateien schreiben';

  @override
  String get settingsWriteFilesHint =>
      'Jede Änderung auch direkt in die Buchdatei schreiben: beim Speichern, bei Sammeländerungen, im Abgleich, bei der Übernahme aus dem Eingang und beim Umbenennen oder Entfernen von Autoren, Reihen und Genres. Geschrieben wird in EPUB (auch ein eigenes Cover und die ISBN), CBZ (als ComicInfo.xml), PDF (Titel, Autoren, Beschreibung, Genres) und Hörbücher. Dann bleiben die Angaben erhalten, auch wenn die Bibliothek neu eingelesen wird. CBR, CB7, MOBI, AZW3 und FB2 lassen sich nicht beschreiben; ihre Angaben kommen auf Wunsch in eine Datei daneben. Ausgeschaltet bleibt die Datei unverändert, bis du „In Datei schreiben“ wählst.';

  @override
  String get settingWriteOnSave => 'Beim Speichern auch in die Datei schreiben';

  @override
  String get err_saved_not_written =>
      'Gespeichert, aber nicht in die Datei geschrieben.';

  @override
  String get publisher => 'Verlag';

  @override
  String get tagPresent => 'Schon vorhanden';

  @override
  String tagRestore(String tag) {
    return '„$tag“ wieder aufnehmen';
  }

  @override
  String tagRemove(String tag) {
    return '„$tag“ nicht übernehmen';
  }

  @override
  String removeNameConfirm(String name, String books) {
    return '„$name“ von allen Büchern entfernen? Betroffen: $books.\n\nDie Bücher selbst bleiben. Der Server merkt sich das, damit es beim nächsten Scan nicht aus den Dateien zurückkommt. Ist „Beim Speichern auch in die Datei schreiben“ eingeschaltet, werden auch die Dateien angepasst.';
  }

  @override
  String get nameRemoved => 'Entfernt';

  @override
  String get canChangePassword => 'Darf sein Passwort ändern';

  @override
  String get canChangePasswordHint =>
      'Aus z. B. für ein gemeinsames Demo-Konto';

  @override
  String get passwordFixed => 'Passwort fest';

  @override
  String get err_password_change_disabled =>
      'Für dieses Konto ist das Ändern des Passworts gesperrt.';

  @override
  String matchSeries(String name, String number) {
    return '$name · Band $number';
  }

  @override
  String matchIssues(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Hefte',
      one: '1 Heft',
    );
    return '$_temp0';
  }

  @override
  String get autoMatch => 'Automatischer Abgleich';

  @override
  String get autoMatchHint =>
      'Sucht Metadaten online und übernimmt nur sichere Treffer. Alles andere landet in „Abgleich prüfen“.';

  @override
  String get autoMatchFor => 'Automatischer Abgleich für diese Bibliothek';

  @override
  String get autoMatchWhen => 'Wann';

  @override
  String get autoMatchOnScan => 'Neue Bücher gleich nach dem Einlesen';

  @override
  String get autoMatchNightly => 'Nachts Bücher mit Lücken nachholen';

  @override
  String get autoMatchNightlyLimit => 'Höchstens pro Nacht';

  @override
  String get autoMatchRunNow => 'Jetzt für diese Bibliothek starten';

  @override
  String autoMatchStatus(int unmatched, int queued) {
    return '$unmatched Bücher noch nie abgeglichen · $queued warten';
  }

  @override
  String autoMatchQueued(int count) {
    return '$count Bücher eingereiht';
  }

  @override
  String get autoMatchWhat => 'Was übernommen wird';

  @override
  String get autoMatchOnlyEmpty => 'Nur leere Felder füllen';

  @override
  String get autoMatchOverwrite => 'Auch vorhandene überschreiben';

  @override
  String get autoMatchNever =>
      'Gesperrte Felder bleiben immer unberührt. Autoren ändert der Abgleich nie, den Titel nur, wenn er angehakt ist; ein Titel aus dem Dateinamen gilt als leer. Genres kommen hinzu, vorhandene bleiben. Seitenzahl und Dauer füllt er nur, wo die Datei selbst keine liefert.';

  @override
  String get autoMatchFile =>
      'In die Datei geschrieben wird nur, wenn „Beim Speichern auch in die Datei schreiben“ an ist.';

  @override
  String get autoMatchSources => 'Quellen in dieser Reihenfolge';

  @override
  String get autoMatchSourcesHint =>
      'Gewählt ist, was zur Bibliothek passt; ziehen zum Umsortieren.';

  @override
  String get autoMatchSafe => 'Wann ein Treffer als sicher gilt';

  @override
  String get autoMatchSafeHint => 'Gilt nur für diese Bibliothek.';

  @override
  String get autoMatchIsbn => 'Gleiche ISBN';

  @override
  String get autoMatchIsbnHint => 'gilt immer als sicher';

  @override
  String get autoMatchMinScore => 'Mindestens „passt zu“';

  @override
  String get autoMatchMinScoreHint => 'Titel, Autor und Jahr zusammen';

  @override
  String get autoMatchLead => 'Vorsprung vor dem zweitbesten Treffer';

  @override
  String get autoMatchLeadHint =>
      'Liegen zwei Bücher fast gleichauf, ist unklar, welches gemeint ist. Andere Ausgaben desselben Buchs zählen nicht.';

  @override
  String autoMatchLeadValue(int n) {
    return '$n Prozentpunkte';
  }

  @override
  String get autoMatchBonus => 'Nummer vor dem Titel passt zum Band';

  @override
  String get autoMatchBonusHint =>
      '„005 - …“ und Band 5 der Quelle: 5 Punkte mehr, der Titel bleibt';

  @override
  String get autoMatchComic => 'Comics: Reihe und Heftnummer müssen passen';

  @override
  String get scoreInfo => 'So wird „passt zu“ gezählt';

  @override
  String get scoreInfoIntro =>
      'Jeder Treffer wird mit deinem Buch verglichen. Die Punkte ergeben die Prozentzahl, höchstens 100.';

  @override
  String get scoreTitleSame => 'Titel genau gleich';

  @override
  String get scoreTitleStart => 'Titel fängt gleich an (z. B. mit Untertitel)';

  @override
  String get scoreTitlePart => 'Titel nur teilweise gleich';

  @override
  String get scoreTitlePartValue => 'anteilig bis 50';

  @override
  String get scoreAuthor => 'Autor passt (Nachname)';

  @override
  String get scoreComic => 'Comics: Reihe und Heft passen (statt Autor)';

  @override
  String get scoreYear => 'Erscheinungsjahr passt';

  @override
  String get scoreBand => 'Nummer vor dem Titel = Band der Quelle';

  @override
  String get scoreIsbn => 'Gleiche ISBN';

  @override
  String get scoreIsbnValue => '90 bis 100';

  @override
  String get scoreNumberNote =>
      'Die Nummer vor dem Titel („005 - “) zählt beim Titel nicht mit.';

  @override
  String get scoreExample =>
      'Beispiel: „005 - Borkumer Inselglitzer“ von Dörte Jensen gegen „Borkumer Inselglitzer. Ostfrieslandkrimi“, Band 5: Titel fängt gleich an 48 + Autor 30 + Band 5 = 83 %.';

  @override
  String get scoreLeadNote =>
      'Vorsprung: Hat der beste Treffer 82 % und ein anderes Buch 78 %, sind beide fast gleich gut. Dann landet das Buch in „Abgleich prüfen“, auch über der Mindestgrenze.';

  @override
  String get reviewMatches => 'Abgleich prüfen';

  @override
  String get reviewMatchesHint =>
      'Treffer, die der automatische Abgleich nicht allein übernommen hat';

  @override
  String reviewTab(int n) {
    return 'Prüfen · $n';
  }

  @override
  String appliedTab(int n) {
    return 'Übernommen · $n';
  }

  @override
  String noHitTab(int n) {
    return 'Kein Treffer · $n';
  }

  @override
  String autoMatchRunning(String library, int n) {
    return 'Läuft: $library · $n warten';
  }

  @override
  String acceptAbove(int n) {
    return 'Alle ab $n % übernehmen';
  }

  @override
  String acceptAboveConfirm(int n) {
    return 'Alle Treffer mit mindestens $n % übernehmen? Jede Übernahme lässt sich einzeln rückgängig machen.';
  }

  @override
  String acceptedCount(int n) {
    return '$n übernommen';
  }

  @override
  String seriesReadOf(int read, int count) {
    return '$read/$count';
  }

  @override
  String get clearQueue => 'Leeren';

  @override
  String get clearQueueConfirm =>
      'Die wartenden Bücher werden nicht abgeglichen. Bereits geprüfte, übernommene und Bücher ohne Treffer bleiben. Warteschlange leeren?';

  @override
  String get takeOver => 'Übernehmen';

  @override
  String get compareHit => 'Vergleichen';

  @override
  String get skipHit => 'Überspringen';

  @override
  String get undoHit => 'Rückgängig';

  @override
  String get undone => 'Rückgängig gemacht';

  @override
  String get searchMyself => 'Selbst suchen';

  @override
  String get nothingToReview => 'Nichts zu prüfen.';

  @override
  String get reasonIsbn => 'gleiche ISBN';

  @override
  String get reasonScore => 'sicherer Treffer';

  @override
  String get reasonManual => 'von Hand übernommen';

  @override
  String get reasonBelowMin => 'unter der Mindestgrenze';

  @override
  String get reasonClose => 'zwei Bücher fast gleich gut';

  @override
  String get reasonComic => 'Reihe oder Heft passt nicht';

  @override
  String get reasonNoHit => 'nichts gefunden';

  @override
  String statusReview(int n) {
    return '$n zu prüfen';
  }

  @override
  String get showControls => 'Sortierung und Filter zeigen';

  @override
  String get hideControls => 'Sortierung und Filter ausblenden';

  @override
  String get sortAscending => 'Aufsteigend';

  @override
  String get sortDescending => 'Absteigend';

  @override
  String activeFilters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Filter',
      one: '1 Filter',
    );
    return '$_temp0';
  }

  @override
  String get err_provider_paused =>
      'Die Quelle pausiert gerade (Abfragelimit erreicht oder gestört). Bitte später noch einmal versuchen.';

  @override
  String providerPausedUntil(String provider, String time) {
    return '$provider pausiert bis $time (Limit erreicht oder gestört)';
  }

  @override
  String get err_comic_unreadable =>
      'Dieser Comic lässt sich nicht entpacken. Er ist beschädigt, hat ein Passwort oder ist auf eine Art gepackt, die Cartarium nicht lesen kann.';

  @override
  String get autoSleep => 'Nachts automatisch einschalten';

  @override
  String get autoSleepHint =>
      'Startet beim Hören in diesem Zeitraum von selbst. Schaltest du ihn dabei aus, bleibt er bis zum Ende des Zeitraums aus.';

  @override
  String get autoSleepFrom => 'Von';

  @override
  String get autoSleepTo => 'Bis';

  @override
  String get bookFolders => 'Bücherordner';

  @override
  String get navAudiodramas => 'Hörspiele';

  @override
  String get hideAudiodramas => 'Hörspiele ausblenden';

  @override
  String get customizeMenuHint =>
      'Ziehen ändert die Reihenfolge, der Schalter blendet einen Punkt aus dem Menü aus.';

  @override
  String showInMenu(String name) {
    return '$name im Menü zeigen';
  }

  @override
  String get audioUnitQuestion => 'Was ist ein Titel?';

  @override
  String get audioUnitFolder => 'Jeder Ordner';

  @override
  String get audioUnitFile => 'Jede Datei';

  @override
  String get audioUnitFolderHint =>
      'Alle Dateien eines Ordners gehören zusammen, z. B. Kapitel oder CDs.';

  @override
  String get audioUnitFileHint =>
      'Jede Datei ist ein eigener Titel, auch wenn viele in einem Ordner liegen.';

  @override
  String get audioUnitChangeConfirm =>
      'Die Bibliothek wird neu eingelesen und anders aufgeteilt. Der Hörstand bleibt dabei nur für einen Teil der Titel erhalten.';

  @override
  String get audioUnitChangeAction => 'Umstellen';

  @override
  String get err_library_scanning =>
      'Die Bibliothek wird gerade eingelesen. Bitte danach noch einmal versuchen.';

  @override
  String get imprintTitle => 'Impressum';

  @override
  String get imprintBasis => 'Angaben gemäß § 5 DDG';

  @override
  String get imprintBody =>
      '**Anbieter**\nPeter Schäfer\nMartin-Luther-Straße 6\n72108 Rottenburg am Neckar\nDeutschland\n\n**Kontakt**\nTelefon: 0171 1406028\nE-Mail: info@retropeter.de\n\n**Verantwortlich für den Inhalt**\nPeter Schäfer, Anschrift wie oben\n\n**Hinweis**\nCartarium ist ein Open-Source-Projekt (AGPL v3 oder neuer). Der Name und das Logo sind nicht von der Lizenz abgedeckt.';

  @override
  String get privacyScope =>
      'für die Apps von Cartarium und www.cartarium.de · Stand: Dezember 2026';

  @override
  String get privacyWebsite => 'Vollständiger Text mit den Angaben zur Website';

  @override
  String get privacyShortTitle => 'Kurz gesagt';

  @override
  String get privacyShortBody =>
      'Cartarium erstellt keine Nutzerprofile und trackt dich nicht. Die App spricht nur mit dem Cartarium Server, den du selbst angibst. Es gibt kein Konto bei uns, keine Werbung und keine Analyse.';

  @override
  String get privacyControllerTitle => 'Verantwortlich';

  @override
  String get privacyControllerBody =>
      'Peter Schäfer\nMartin-Luther-Straße 6\n72108 Rottenburg am Neckar\nDeutschland\nTelefon: 0171 1406028\nE-Mail: info@retropeter.de\nWeitere Angaben im Impressum.';

  @override
  String get privacyAppsTitle => 'Die Apps (Android und iOS)';

  @override
  String get privacyAppsBody =>
      'Die Apps sind Clients für selbst gehostete Cartarium Server. Sie übertragen keine Daten an uns.\n\n**Verbindung nur zu deinem Server.** Die Apps verbinden sich ausschließlich mit der Server-Adresse, die du eingibst. Für die Verarbeitung dort (Konten, Bücher, Lesestände, Notizen) ist der Betreiber dieses Servers verantwortlich – in der Regel du selbst. Unverschlüsseltes http akzeptieren die Apps nur für Adressen im lokalen Netz und im VPN; überall sonst verlangen sie https. Meldest du dich per OIDC an, öffnet die App dafür die Seite des Anbieters, den der Betreiber eingestellt hat.\n\n**Auf deinem Gerät gespeichert.** Server-Adresse, deine Anmeldung, dein Benutzername, deine Einstellungen, zuletzt geöffnete Bücher im Zwischenspeicher und die Bücher, die du bewusst offline speicherst, samt Lesestand. Die Anmeldung besteht aus Zugangsschlüsseln, nicht aus deinem Passwort, und liegt im geschützten Schlüsselspeicher des Systems (Android Keystore bzw. iOS-Schlüsselbund). Bücher und Einstellungen liegen unverschlüsselt im eigenen Bereich der App. Diese Daten verlassen dein Gerät nicht, außer zu deinem Server.\n\n**Dateien, Kamera und Mikrofon.** Die Apps nutzen weder Kamera noch Mikrofon. Auf Dateien und Fotos greifen sie nur zu, wenn du selbst etwas zum Hochladen auswählst; es wird an deinen Server übertragen, nirgendwo sonst hin. Mitteilungen dienen nur der Steuerung der Hörbuch-Wiedergabe.\n\n**Keine Analyse, keine Werbung, keine Absturzberichte** an uns oder Dritte.\n\n**Löschen.** Meldest du dich ab, löscht die App die Anmeldung, den Zwischenspeicher und die offline gespeicherten Bücher. Beim Deinstallieren werden Bücher und Einstellungen gelöscht. Unter iOS bleibt die Anmeldung im Schlüsselbund des Geräts erhalten; melde dich vorher in der App ab, wenn du das nicht möchtest.';

  @override
  String get privacyServerTitle => 'Server und Weboberfläche';

  @override
  String get privacyServerBody =>
      'Die Server-Software wird von dir oder einem anderen Betreiber selbst betrieben. Konten (Benutzername, Anzeigename, Passwort nur als Hash, auf Wunsch eine E-Mail-Adresse), Lesestände, Lesezeiten, Notizen, Bewertungen, Regale und die Merkliste liegen dort unverschlüsselt und sind für den Betreiber lesbar. Bei jeder Anmeldung und jedem Fehlversuch schreibt der Server Benutzername und IP-Adresse in sein Protokoll; die Einträge bleiben so lange, wie Docker das Container-Protokoll aufbewahrt.\n\n**Was der Server nach außen sendet.** Die Metadatensuche und der automatische Abgleich, wenn er eingeschaltet ist, schicken Suchbegriffe wie Titel, Autor oder ISBN an Open Library, Google Books, die Deutsche Nationalbibliothek, Audible, Hardcover oder Comic Vine (die beiden letzten nur mit eigenem Schlüssel) und laden Cover von dort und von archive.org. Jede Quelle lässt sich in den Einstellungen abschalten. Der E-Mail-Versand nutzt den eingestellten Mailserver, die Anmeldung per OIDC den eingestellten Anbieter. Sonst sendet der Server nichts nach außen, auch nicht an uns.\n\n**Weboberfläche.** Sie speichert deine Anmeldung und deine Einstellungen im lokalen Speicher deines Browsers. Sie setzt keine Cookies. Wer einen Server für andere betreibt, muss selbst über die Verarbeitung informieren.';

  @override
  String get privacyStoresTitle => 'App Store und GitHub';

  @override
  String get privacyStoresBody =>
      'Wenn du Cartarium über TestFlight oder den App Store, als APK von GitHub oder als Server-Image aus der GitHub Container Registry lädst, verarbeiten Apple bzw. GitHub dabei Daten nach ihren eigenen Datenschutzbestimmungen. Wir erhalten von dort höchstens zusammengefasste Statistiken, aus denen du nicht erkennbar bist.';

  @override
  String get privacyRightsTitle => 'Deine Rechte';

  @override
  String get privacyRightsBody =>
      'Du hast das Recht auf Auskunft, Berichtigung, Löschung, Einschränkung der Verarbeitung, Datenübertragbarkeit und Widerspruch (Art. 15–21 DSGVO). Wende dich dafür an die oben genannte Adresse. Außerdem kannst du dich bei einer Datenschutz-Aufsichtsbehörde beschweren, zum Beispiel beim Landesbeauftragten für den Datenschutz und die Informationsfreiheit Baden-Württemberg.';

  @override
  String get err_http_not_local =>
      'Unverschlüsselt (http) verbindet die App nur ins eigene Netz. Für diese Adresse bitte https verwenden.';

  @override
  String get err_invalid_server_url => 'Das ist keine gültige Server-Adresse.';

  @override
  String get err_certificate =>
      'Das Zertifikat des Servers ist ungültig. Die App verbindet deshalb nicht.';

  @override
  String get err_wrong_server => 'Dies ist kein Cartarium Server.';

  @override
  String discSummary(int count, String size, String duration) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dateien',
      one: '1 Datei',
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
      other: '$count Titel',
      one: '1 Titel',
      zero: 'Keine Titel',
    );
    return '$_temp0';
  }

  @override
  String libraryGroupInfo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bibliotheken',
      one: '1 Bibliothek',
    );
    return '$_temp0';
  }

  @override
  String get perFolder => 'pro Ordner';

  @override
  String get perFile => 'pro Datei';

  @override
  String get libraryActions => 'Aktionen';

  @override
  String get libraryKind => 'Art der Bibliothek';

  @override
  String get libraryKindEbookHint =>
      'Erscheint unter „Bibliothek“. Audiodateien werden übergangen, CBZ, CBR und CB7 stehen unter „Comics“.';

  @override
  String get libraryKindComicHint =>
      'Erscheint unter „Comics“, auch PDF und EPUB. Audiodateien werden übergangen.';

  @override
  String get libraryKindAudioHint =>
      'Nur Audiodateien; E-Books, Comics und PDFs werden übergangen.';

  @override
  String libraryKindChangeConfirm(String kind) {
    return 'Die Bibliothek wird als „$kind“ neu eingelesen. Was nicht dazu passt, verschwindet samt Lese- und Hörstand aus Cartarium. Die Dateien selbst bleiben unangetastet.';
  }

  @override
  String get libraryKindMissing => 'Art noch nicht festgelegt';

  @override
  String get libraryKindMissingHint =>
      'Diese Bibliotheken stammen aus einer älteren Version und lesen noch alles ein. Lege für jede fest, was sie ist. Danach nimmt sie nur noch auf, was dazu passt.';

  @override
  String get libraryKindSet => 'Art festlegen';

  @override
  String get libraryKindSettings => 'Art der Bibliothek';

  @override
  String get err_wrong_library_kind =>
      'Diese Datei passt nicht zur Art der gewählten Bibliothek.';

  @override
  String get navComics => 'Comics';

  @override
  String get navMore => 'Mehr';

  @override
  String get libraryKindMissingOne =>
      'Diese Bibliothek stammt aus einer älteren Version und liest noch alles ein. Sobald du ihre Art festlegst, nimmt sie nur noch auf, was dazu passt.';

  @override
  String get settingsScan => 'Bibliotheksscan';

  @override
  String get settingsScanHint =>
      'Wie der Server neue und geänderte Dateien einliest.';

  @override
  String get settingFastScan => 'Schneller Bibliotheksscan';

  @override
  String get settingFastScanHint =>
      'Liest mehrere Bücher gleichzeitig statt eins nach dem anderen.';

  @override
  String get settingFastScanWarning =>
      'Braucht deutlich mehr Rechenleistung, Arbeitsspeicher und Festplattenzugriffe. Auf schwächeren NAS-Geräten reagiert der Server während des Scans langsamer. Es wird weiterhin nur eine Bibliothek zur Zeit eingelesen.';

  @override
  String get settingWriteSidecar => 'Sonst eine Datei daneben anlegen';

  @override
  String get settingWriteSidecarHint =>
      'Für Formate, die sich nicht beschreiben lassen: MOBI, AZW3, FB2, CBR und CB7. Beispiel: Buch.mobi.opf';

  @override
  String get settingsConvertComics => 'Comics umwandeln';

  @override
  String get settingsConvertComicsHint =>
      'Eine CBZ lässt sich beschreiben und öffnet im Leser sofort, CBR und CB7 nicht. Was sich nicht umwandeln lässt (mit Passwort, beschädigt, Name schon vergeben), bleibt, wie es ist, und steht im Protokoll.';

  @override
  String get settingConvertComics => 'CBR und CB7 in CBZ umwandeln';

  @override
  String get settingConvertComicsHint =>
      'Beim Einlesen und bei der Übernahme aus dem Eingang.';

  @override
  String get settingConvertComicsWarning =>
      'Das Original wird gelöscht, sobald die neue CBZ geprüft ist. Das lässt sich nicht rückgängig machen.';

  @override
  String convertComicsConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Comics werden beim nächsten Einlesen umgewandelt.',
      one: '1 Comic wird beim nächsten Einlesen umgewandelt.',
      zero: 'In den Bibliotheken liegt zurzeit kein CBR oder CB7.',
    );
    return 'CBR und CB7 in CBZ umwandeln?\n\n$_temp0 Neue kommen künftig gleich als CBZ an. Die Originale werden gelöscht, sobald die neue Datei geprüft ist. Das lässt sich nicht rückgängig machen.';
  }

  @override
  String get convertComicsAction => 'Umwandeln';

  @override
  String get auditComicsConverted => 'Comics in CBZ umgewandelt';

  @override
  String get auditComicsNotConverted => 'Comics nicht umgewandelt';

  @override
  String taskAutoMatch(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'noch $count Bücher',
      one: 'noch 1 Buch',
    );
    return 'Metadatenabgleich: $_temp0';
  }

  @override
  String taskAutoMatchIn(String library, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'noch $count Bücher',
      one: 'noch 1 Buch',
    );
    return 'Metadatenabgleich: $library, $_temp0';
  }

  @override
  String taskAutoMatchPaused(String provider, String time) {
    return '$provider pausiert bis $time';
  }

  @override
  String get auditAutoMatchRun => 'Abgleich gestartet';

  @override
  String get auditAutoMatchCleared => 'Warteschlange des Abgleichs geleert';

  @override
  String get auditAutoMatchSetting => 'Abgleich eingestellt';

  @override
  String get auditAutoMatchAccept => 'Abgleich übernommen';

  @override
  String get auditAutoMatchAcceptAll => 'Alle Abgleiche übernommen';

  @override
  String get auditAutoMatchUndo => 'Abgleich rückgängig gemacht';

  @override
  String get auditMetadataBulkEdit => 'Mehrere Bücher bearbeitet';

  @override
  String get auditWrittenToFile => 'In Datei geschrieben';

  @override
  String get auditMissingDeleted => 'Fehlende Bücher gelöscht';

  @override
  String get auditNameRemoved => 'Name entfernt';

  @override
  String get auditLibraryReread => 'Bibliothek neu aus den Dateien eingelesen';

  @override
  String get auditBookSent => 'An eReader gesendet';

  @override
  String get auditEmailTest => 'Test-Mail gesendet';

  @override
  String matchStepOf(int n, int total) {
    return '$n von $total';
  }

  @override
  String matchTakeNext(int count) {
    return '$count übernehmen & weiter';
  }

  @override
  String get matchNothingPicked => 'Nichts angehakt';

  @override
  String get matchDoneNext => 'Erledigt & weiter';

  @override
  String get matchOtherHits => 'Andere Treffer';

  @override
  String get matchShowAll => 'Alle Felder zeigen';

  @override
  String get matchShowDiff => 'Nur Unterschiede zeigen';

  @override
  String get subtitle => 'Untertitel';

  @override
  String get edition => 'Auflage';

  @override
  String get abridgement => 'Fassung';

  @override
  String get abridged => 'Gekürzt';

  @override
  String get unabridged => 'Ungekürzt';

  @override
  String get unknown => 'Unbekannt';

  @override
  String get credits => 'Weitere Mitwirkende';

  @override
  String get roleTranslator => 'Übersetzer';

  @override
  String get rolePenciller => 'Zeichner';

  @override
  String get roleInker => 'Tusche';

  @override
  String get roleColorist => 'Farben';

  @override
  String get roleLetterer => 'Lettering';

  @override
  String get roleCoverArtist => 'Cover-Zeichner';

  @override
  String get roleEditor => 'Redaktion';

  @override
  String get storyArc => 'Handlungsbogen';

  @override
  String get storyArcs => 'Handlungsbögen';

  @override
  String get storyArcPart => 'Teil';

  @override
  String get addStoryArc => 'Weiterer Handlungsbogen';

  @override
  String taskReread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'noch $count Bücher',
      one: 'noch 1 Buch',
    );
    return 'Bücher neu einlesen: $_temp0';
  }

  @override
  String get taskRereadHint =>
      'Einmalig nach dem Update: Cover in voller Größe und neue Angaben aus den Dateien';

  @override
  String get bulkDiffers => 'Verschieden';

  @override
  String get bulkForAll => 'Für alle ändern';

  @override
  String bulkFieldForAll(String field, int count) {
    return '$field · für alle $count';
  }

  @override
  String bulkClearsAll(String field, int count) {
    return 'Leer lassen löscht $field bei allen $count';
  }

  @override
  String bulkSomeLocked(int locked, int count) {
    return 'Bei $locked von $count gesperrt – antippen sperrt bei allen';
  }
}
