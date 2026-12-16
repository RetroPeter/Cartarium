import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of L
/// returned by `L.of(context)`.
///
/// Applications need to include `L.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: L.localizationsDelegates,
///   supportedLocales: L.supportedLocales,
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
/// be consistent with the languages listed in the L.supportedLocales
/// property.
abstract class L {
  L(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static L of(BuildContext context) {
    return Localizations.of<L>(context, L)!;
  }

  static const LocalizationsDelegate<L> delegate = _LDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @appName.
  ///
  /// In de, this message translates to:
  /// **'Cartarium'**
  String get appName;

  /// No description provided for @ok.
  ///
  /// In de, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @cancel.
  ///
  /// In de, this message translates to:
  /// **'Abbrechen'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In de, this message translates to:
  /// **'Speichern'**
  String get save;

  /// No description provided for @delete.
  ///
  /// In de, this message translates to:
  /// **'Löschen'**
  String get delete;

  /// No description provided for @retry.
  ///
  /// In de, this message translates to:
  /// **'Erneut versuchen'**
  String get retry;

  /// No description provided for @close.
  ///
  /// In de, this message translates to:
  /// **'Schließen'**
  String get close;

  /// No description provided for @add.
  ///
  /// In de, this message translates to:
  /// **'Hinzufügen'**
  String get add;

  /// No description provided for @edit.
  ///
  /// In de, this message translates to:
  /// **'Bearbeiten'**
  String get edit;

  /// No description provided for @saved.
  ///
  /// In de, this message translates to:
  /// **'Gespeichert'**
  String get saved;

  /// No description provided for @loading.
  ///
  /// In de, this message translates to:
  /// **'Wird geladen …'**
  String get loading;

  /// No description provided for @errorNetwork.
  ///
  /// In de, this message translates to:
  /// **'Server nicht erreichbar. Prüfe die Adresse und deine Verbindung.'**
  String get errorNetwork;

  /// No description provided for @errorGeneric.
  ///
  /// In de, this message translates to:
  /// **'Etwas ist schiefgelaufen ({code}).'**
  String errorGeneric(String code);

  /// No description provided for @err_invalid_credentials.
  ///
  /// In de, this message translates to:
  /// **'Benutzername oder Passwort ist falsch.'**
  String get err_invalid_credentials;

  /// No description provided for @err_too_many_attempts.
  ///
  /// In de, this message translates to:
  /// **'Zu viele Fehlversuche. Bitte warte 15 Minuten.'**
  String get err_too_many_attempts;

  /// No description provided for @err_unauthorized.
  ///
  /// In de, this message translates to:
  /// **'Bitte melde dich erneut an.'**
  String get err_unauthorized;

  /// No description provided for @err_forbidden.
  ///
  /// In de, this message translates to:
  /// **'Dafür fehlen dir die Rechte.'**
  String get err_forbidden;

  /// No description provided for @err_already_exists.
  ///
  /// In de, this message translates to:
  /// **'Das gibt es schon.'**
  String get err_already_exists;

  /// No description provided for @err_already_set_up.
  ///
  /// In de, this message translates to:
  /// **'Der Server ist schon eingerichtet.'**
  String get err_already_set_up;

  /// No description provided for @err_password_too_short.
  ///
  /// In de, this message translates to:
  /// **'Das Passwort ist zu kurz (mindestens 8 Zeichen).'**
  String get err_password_too_short;

  /// No description provided for @err_password_too_long.
  ///
  /// In de, this message translates to:
  /// **'Das Passwort ist zu lang.'**
  String get err_password_too_long;

  /// No description provided for @err_wrong_password.
  ///
  /// In de, this message translates to:
  /// **'Das aktuelle Passwort stimmt nicht.'**
  String get err_wrong_password;

  /// No description provided for @err_invalid_username.
  ///
  /// In de, this message translates to:
  /// **'Ungültiger Benutzername.'**
  String get err_invalid_username;

  /// No description provided for @err_path_not_found.
  ///
  /// In de, this message translates to:
  /// **'Ordner nicht gefunden.'**
  String get err_path_not_found;

  /// No description provided for @err_paths_required.
  ///
  /// In de, this message translates to:
  /// **'Bitte mindestens einen Ordner angeben.'**
  String get err_paths_required;

  /// No description provided for @err_name_required.
  ///
  /// In de, this message translates to:
  /// **'Bitte einen Namen angeben.'**
  String get err_name_required;

  /// No description provided for @err_cannot_delete_self.
  ///
  /// In de, this message translates to:
  /// **'Du kannst dich nicht selbst löschen.'**
  String get err_cannot_delete_self;

  /// No description provided for @err_cannot_demote_self.
  ///
  /// In de, this message translates to:
  /// **'Du kannst dir die Admin-Rechte nicht selbst entziehen.'**
  String get err_cannot_demote_self;

  /// No description provided for @err_provider_unavailable.
  ///
  /// In de, this message translates to:
  /// **'Die Metadatenquelle ist gerade nicht erreichbar.'**
  String get err_provider_unavailable;

  /// No description provided for @err_write_failed.
  ///
  /// In de, this message translates to:
  /// **'Schreiben in die Datei fehlgeschlagen. Das Original ist unverändert.'**
  String get err_write_failed;

  /// No description provided for @err_unsupported_file.
  ///
  /// In de, this message translates to:
  /// **'Dieses Format wird nicht unterstützt.'**
  String get err_unsupported_file;

  /// No description provided for @err_email_not_configured.
  ///
  /// In de, this message translates to:
  /// **'E-Mail ist auf dem Server nicht eingerichtet.'**
  String get err_email_not_configured;

  /// No description provided for @err_oidc_failed.
  ///
  /// In de, this message translates to:
  /// **'Anmeldung über den Anmeldedienst fehlgeschlagen.'**
  String get err_oidc_failed;

  /// No description provided for @err_book_not_found.
  ///
  /// In de, this message translates to:
  /// **'Buch nicht gefunden.'**
  String get err_book_not_found;

  /// No description provided for @serverAddress.
  ///
  /// In de, this message translates to:
  /// **'Server-Adresse'**
  String get serverAddress;

  /// No description provided for @serverAddressHint.
  ///
  /// In de, this message translates to:
  /// **'z. B. http://192.168.178.30:6060'**
  String get serverAddressHint;

  /// No description provided for @username.
  ///
  /// In de, this message translates to:
  /// **'Benutzername'**
  String get username;

  /// No description provided for @password.
  ///
  /// In de, this message translates to:
  /// **'Passwort'**
  String get password;

  /// No description provided for @stayLoggedIn.
  ///
  /// In de, this message translates to:
  /// **'Angemeldet bleiben'**
  String get stayLoggedIn;

  /// No description provided for @login.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get login;

  /// No description provided for @loginWelcome.
  ///
  /// In de, this message translates to:
  /// **'Willkommen zurück in deinem Archiv'**
  String get loginWelcome;

  /// No description provided for @or.
  ///
  /// In de, this message translates to:
  /// **'oder'**
  String get or;

  /// No description provided for @loginWith.
  ///
  /// In de, this message translates to:
  /// **'Mit {provider} anmelden'**
  String loginWith(String provider);

  /// No description provided for @setupTitle.
  ///
  /// In de, this message translates to:
  /// **'Server einrichten'**
  String get setupTitle;

  /// No description provided for @setupIntro.
  ///
  /// In de, this message translates to:
  /// **'Lege das erste Konto an. Es bekommt alle Admin-Rechte.'**
  String get setupIntro;

  /// No description provided for @setupCreate.
  ///
  /// In de, this message translates to:
  /// **'Konto anlegen'**
  String get setupCreate;

  /// No description provided for @displayName.
  ///
  /// In de, this message translates to:
  /// **'Anzeigename'**
  String get displayName;

  /// No description provided for @passwordRepeat.
  ///
  /// In de, this message translates to:
  /// **'Passwort wiederholen'**
  String get passwordRepeat;

  /// No description provided for @passwordsDiffer.
  ///
  /// In de, this message translates to:
  /// **'Die Passwörter stimmen nicht überein.'**
  String get passwordsDiffer;

  /// No description provided for @fieldRequired.
  ///
  /// In de, this message translates to:
  /// **'Bitte ausfüllen'**
  String get fieldRequired;

  /// No description provided for @connect.
  ///
  /// In de, this message translates to:
  /// **'Verbinden'**
  String get connect;

  /// No description provided for @changeServer.
  ///
  /// In de, this message translates to:
  /// **'Server wechseln'**
  String get changeServer;

  /// No description provided for @navHome.
  ///
  /// In de, this message translates to:
  /// **'Start'**
  String get navHome;

  /// No description provided for @navLibrary.
  ///
  /// In de, this message translates to:
  /// **'Bibliothek'**
  String get navLibrary;

  /// No description provided for @navAudiobooks.
  ///
  /// In de, this message translates to:
  /// **'Hörbücher'**
  String get navAudiobooks;

  /// No description provided for @navShelves.
  ///
  /// In de, this message translates to:
  /// **'Regale'**
  String get navShelves;

  /// No description provided for @navSearch.
  ///
  /// In de, this message translates to:
  /// **'Suche'**
  String get navSearch;

  /// No description provided for @navAdmin.
  ///
  /// In de, this message translates to:
  /// **'Verwaltung'**
  String get navAdmin;

  /// No description provided for @navSettings.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen'**
  String get navSettings;

  /// No description provided for @navUsers.
  ///
  /// In de, this message translates to:
  /// **'Benutzer'**
  String get navUsers;

  /// No description provided for @navProfile.
  ///
  /// In de, this message translates to:
  /// **'Profil'**
  String get navProfile;

  /// No description provided for @mainNavigation.
  ///
  /// In de, this message translates to:
  /// **'Hauptnavigation'**
  String get mainNavigation;

  /// No description provided for @continueReading.
  ///
  /// In de, this message translates to:
  /// **'Weiterlesen'**
  String get continueReading;

  /// No description provided for @newInArchive.
  ///
  /// In de, this message translates to:
  /// **'Neu im Archiv'**
  String get newInArchive;

  /// No description provided for @yourShelves.
  ///
  /// In de, this message translates to:
  /// **'Deine Regale'**
  String get yourShelves;

  /// No description provided for @emptyLibrary.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Bücher. Lege in der Verwaltung eine Bibliothek an.'**
  String get emptyLibrary;

  /// No description provided for @emptyLibraryUser.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Bücher sichtbar.'**
  String get emptyLibraryUser;

  /// No description provided for @showAll.
  ///
  /// In de, this message translates to:
  /// **'Alle anzeigen'**
  String get showAll;

  /// No description provided for @filterAll.
  ///
  /// In de, this message translates to:
  /// **'Alle'**
  String get filterAll;

  /// No description provided for @kindEbook.
  ///
  /// In de, this message translates to:
  /// **'E-Books'**
  String get kindEbook;

  /// No description provided for @kindComic.
  ///
  /// In de, this message translates to:
  /// **'Comics'**
  String get kindComic;

  /// No description provided for @kindAudiobook.
  ///
  /// In de, this message translates to:
  /// **'Hörbücher'**
  String get kindAudiobook;

  /// No description provided for @sortBy.
  ///
  /// In de, this message translates to:
  /// **'Sortieren'**
  String get sortBy;

  /// No description provided for @sortTitle.
  ///
  /// In de, this message translates to:
  /// **'Titel'**
  String get sortTitle;

  /// No description provided for @sortAdded.
  ///
  /// In de, this message translates to:
  /// **'Zuletzt hinzugefügt'**
  String get sortAdded;

  /// No description provided for @sortSeries.
  ///
  /// In de, this message translates to:
  /// **'Reihe'**
  String get sortSeries;

  /// No description provided for @searchHint.
  ///
  /// In de, this message translates to:
  /// **'Titel, Autor, Reihe suchen …'**
  String get searchHint;

  /// No description provided for @noResults.
  ///
  /// In de, this message translates to:
  /// **'Keine Treffer.'**
  String get noResults;

  /// No description provided for @gridView.
  ///
  /// In de, this message translates to:
  /// **'Rasteransicht'**
  String get gridView;

  /// No description provided for @listView.
  ///
  /// In de, this message translates to:
  /// **'Listenansicht'**
  String get listView;

  /// No description provided for @percentDone.
  ///
  /// In de, this message translates to:
  /// **'{percent} %'**
  String percentDone(Object percent);

  /// No description provided for @read.
  ///
  /// In de, this message translates to:
  /// **'Lesen'**
  String get read;

  /// No description provided for @listen.
  ///
  /// In de, this message translates to:
  /// **'Anhören'**
  String get listen;

  /// No description provided for @continueAt.
  ///
  /// In de, this message translates to:
  /// **'Weiterlesen · {percent} %'**
  String continueAt(Object percent);

  /// No description provided for @download.
  ///
  /// In de, this message translates to:
  /// **'Herunterladen'**
  String get download;

  /// No description provided for @sendToReader.
  ///
  /// In de, this message translates to:
  /// **'An E-Reader senden'**
  String get sendToReader;

  /// No description provided for @addToShelf.
  ///
  /// In de, this message translates to:
  /// **'Zum Regal'**
  String get addToShelf;

  /// No description provided for @removeFromShelf.
  ///
  /// In de, this message translates to:
  /// **'Aus Regal entfernen'**
  String get removeFromShelf;

  /// No description provided for @tabOverview.
  ///
  /// In de, this message translates to:
  /// **'Übersicht'**
  String get tabOverview;

  /// No description provided for @tabMetadata.
  ///
  /// In de, this message translates to:
  /// **'Metadaten'**
  String get tabMetadata;

  /// No description provided for @tabFiles.
  ///
  /// In de, this message translates to:
  /// **'Dateien'**
  String get tabFiles;

  /// No description provided for @format.
  ///
  /// In de, this message translates to:
  /// **'Format'**
  String get format;

  /// No description provided for @language.
  ///
  /// In de, this message translates to:
  /// **'Sprache'**
  String get language;

  /// No description provided for @published.
  ///
  /// In de, this message translates to:
  /// **'Erschienen'**
  String get published;

  /// No description provided for @series.
  ///
  /// In de, this message translates to:
  /// **'Reihe'**
  String get series;

  /// No description provided for @seriesIndex.
  ///
  /// In de, this message translates to:
  /// **'Band'**
  String get seriesIndex;

  /// No description provided for @isbn.
  ///
  /// In de, this message translates to:
  /// **'ISBN'**
  String get isbn;

  /// No description provided for @title.
  ///
  /// In de, this message translates to:
  /// **'Titel'**
  String get title;

  /// No description provided for @authors.
  ///
  /// In de, this message translates to:
  /// **'Autoren'**
  String get authors;

  /// No description provided for @authorsHint.
  ///
  /// In de, this message translates to:
  /// **'Mehrere mit Komma trennen'**
  String get authorsHint;

  /// No description provided for @narrators.
  ///
  /// In de, this message translates to:
  /// **'Sprecher'**
  String get narrators;

  /// No description provided for @description.
  ///
  /// In de, this message translates to:
  /// **'Beschreibung'**
  String get description;

  /// No description provided for @searchMetadata.
  ///
  /// In de, this message translates to:
  /// **'Metadaten suchen'**
  String get searchMetadata;

  /// No description provided for @writeToFile.
  ///
  /// In de, this message translates to:
  /// **'In Datei schreiben'**
  String get writeToFile;

  /// No description provided for @writeToFileHint.
  ///
  /// In de, this message translates to:
  /// **'Schreibt zuerst in eine Kopie, prüft sie und ersetzt erst dann die Datei.'**
  String get writeToFileHint;

  /// No description provided for @writtenToFile.
  ///
  /// In de, this message translates to:
  /// **'In die Datei geschrieben.'**
  String get writtenToFile;

  /// No description provided for @lockedHint.
  ///
  /// In de, this message translates to:
  /// **'Von Hand bearbeitet · beim Scan geschützt'**
  String get lockedHint;

  /// No description provided for @markRead.
  ///
  /// In de, this message translates to:
  /// **'Als gelesen markieren'**
  String get markRead;

  /// No description provided for @markUnread.
  ///
  /// In de, this message translates to:
  /// **'Als ungelesen markieren'**
  String get markUnread;

  /// No description provided for @pageCount.
  ///
  /// In de, this message translates to:
  /// **'{count} Seiten'**
  String pageCount(int count);

  /// No description provided for @duration.
  ///
  /// In de, this message translates to:
  /// **'Dauer'**
  String get duration;

  /// No description provided for @size.
  ///
  /// In de, this message translates to:
  /// **'Größe'**
  String get size;

  /// No description provided for @added.
  ///
  /// In de, this message translates to:
  /// **'Hinzugefügt'**
  String get added;

  /// No description provided for @metadataResults.
  ///
  /// In de, this message translates to:
  /// **'Treffer aus {provider}'**
  String metadataResults(String provider);

  /// No description provided for @applyResult.
  ///
  /// In de, this message translates to:
  /// **'Übernehmen'**
  String get applyResult;

  /// No description provided for @sent.
  ///
  /// In de, this message translates to:
  /// **'Gesendet.'**
  String get sent;

  /// No description provided for @recipient.
  ///
  /// In de, this message translates to:
  /// **'Empfänger (E-Mail)'**
  String get recipient;

  /// No description provided for @shelves.
  ///
  /// In de, this message translates to:
  /// **'Regale'**
  String get shelves;

  /// No description provided for @newShelf.
  ///
  /// In de, this message translates to:
  /// **'Neues Regal'**
  String get newShelf;

  /// No description provided for @shelfName.
  ///
  /// In de, this message translates to:
  /// **'Name des Regals'**
  String get shelfName;

  /// No description provided for @smartShelf.
  ///
  /// In de, this message translates to:
  /// **'Intelligentes Regal'**
  String get smartShelf;

  /// No description provided for @bookCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Keine Bücher} =1{1 Buch} other{{count} Bücher}}'**
  String bookCount(int count);

  /// No description provided for @noShelves.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Regale.'**
  String get noShelves;

  /// No description provided for @deleteShelfConfirm.
  ///
  /// In de, this message translates to:
  /// **'Regal „{name}“ löschen? Die Bücher bleiben erhalten.'**
  String deleteShelfConfirm(String name);

  /// No description provided for @missingTitle.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Buch nicht mehr vorhanden} other{{count} Bücher nicht mehr vorhanden}}'**
  String missingTitle(int count);

  /// No description provided for @missingBody.
  ///
  /// In de, this message translates to:
  /// **'Die Dateien wurden beim letzten Scan nicht gefunden. Lesefortschritt, Regale und Metadaten bleiben erhalten, bis du entscheidest. Taucht eine Datei wieder auf, ist das Buch automatisch zurück.'**
  String get missingBody;

  /// No description provided for @ignore.
  ///
  /// In de, this message translates to:
  /// **'Ignorieren'**
  String get ignore;

  /// No description provided for @deleteAll.
  ///
  /// In de, this message translates to:
  /// **'Alle löschen'**
  String get deleteAll;

  /// No description provided for @showList.
  ///
  /// In de, this message translates to:
  /// **'Liste anzeigen'**
  String get showList;

  /// No description provided for @hideList.
  ///
  /// In de, this message translates to:
  /// **'Liste ausblenden'**
  String get hideList;

  /// No description provided for @deleteMissingConfirm.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Eintrag endgültig löschen?} other{{count} Einträge endgültig löschen?}} Lesefortschritt und Notizen dazu gehen verloren. Die Dateien selbst sind davon nicht betroffen.'**
  String deleteMissingConfirm(int count);

  /// No description provided for @libraries.
  ///
  /// In de, this message translates to:
  /// **'Bibliotheken'**
  String get libraries;

  /// No description provided for @addLibrary.
  ///
  /// In de, this message translates to:
  /// **'Bibliothek hinzufügen'**
  String get addLibrary;

  /// No description provided for @folder.
  ///
  /// In de, this message translates to:
  /// **'Ordner'**
  String get folder;

  /// No description provided for @books.
  ///
  /// In de, this message translates to:
  /// **'Bücher'**
  String get books;

  /// No description provided for @status.
  ///
  /// In de, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @scanNow.
  ///
  /// In de, this message translates to:
  /// **'Neu scannen'**
  String get scanNow;

  /// No description provided for @scanning.
  ///
  /// In de, this message translates to:
  /// **'Scan läuft'**
  String get scanning;

  /// No description provided for @ready.
  ///
  /// In de, this message translates to:
  /// **'Bereit'**
  String get ready;

  /// No description provided for @deleteLibraryConfirm.
  ///
  /// In de, this message translates to:
  /// **'Bibliothek „{name}“ entfernen? Die Dateien bleiben erhalten.'**
  String deleteLibraryConfirm(String name);

  /// No description provided for @users.
  ///
  /// In de, this message translates to:
  /// **'Benutzer'**
  String get users;

  /// No description provided for @addUser.
  ///
  /// In de, this message translates to:
  /// **'Benutzer anlegen'**
  String get addUser;

  /// No description provided for @isAdmin.
  ///
  /// In de, this message translates to:
  /// **'Admin'**
  String get isAdmin;

  /// No description provided for @canUpload.
  ///
  /// In de, this message translates to:
  /// **'Darf hochladen'**
  String get canUpload;

  /// No description provided for @canEdit.
  ///
  /// In de, this message translates to:
  /// **'Darf Metadaten bearbeiten'**
  String get canEdit;

  /// No description provided for @libraryAccess.
  ///
  /// In de, this message translates to:
  /// **'Sichtbare Bibliotheken'**
  String get libraryAccess;

  /// No description provided for @deleteUserConfirm.
  ///
  /// In de, this message translates to:
  /// **'Benutzer „{name}“ löschen?'**
  String deleteUserConfirm(String name);

  /// No description provided for @server.
  ///
  /// In de, this message translates to:
  /// **'Server'**
  String get server;

  /// No description provided for @libraryStats.
  ///
  /// In de, this message translates to:
  /// **'{books} Bücher · {authors} Autoren · {series} Reihen'**
  String libraryStats(int authors, int books, int series);

  /// No description provided for @appearance.
  ///
  /// In de, this message translates to:
  /// **'Darstellung'**
  String get appearance;

  /// No description provided for @themeSystem.
  ///
  /// In de, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In de, this message translates to:
  /// **'Hell'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In de, this message translates to:
  /// **'Dunkel'**
  String get themeDark;

  /// No description provided for @themeOled.
  ///
  /// In de, this message translates to:
  /// **'OLED'**
  String get themeOled;

  /// No description provided for @languageSetting.
  ///
  /// In de, this message translates to:
  /// **'Sprache'**
  String get languageSetting;

  /// No description provided for @languageSystem.
  ///
  /// In de, this message translates to:
  /// **'Wie das Gerät'**
  String get languageSystem;

  /// No description provided for @changePassword.
  ///
  /// In de, this message translates to:
  /// **'Passwort ändern'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In de, this message translates to:
  /// **'Aktuelles Passwort'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In de, this message translates to:
  /// **'Neues Passwort'**
  String get newPassword;

  /// No description provided for @devicePassword.
  ///
  /// In de, this message translates to:
  /// **'Gerätepasswort'**
  String get devicePassword;

  /// No description provided for @devicePasswordHint.
  ///
  /// In de, this message translates to:
  /// **'Für OPDS-Apps und KOReader. Getrennt vom Anmeldepasswort, damit dieses nie auf dem E-Reader liegt.'**
  String get devicePasswordHint;

  /// No description provided for @devicePasswordSet.
  ///
  /// In de, this message translates to:
  /// **'Eingerichtet'**
  String get devicePasswordSet;

  /// No description provided for @devicePasswordNotSet.
  ///
  /// In de, this message translates to:
  /// **'Nicht eingerichtet'**
  String get devicePasswordNotSet;

  /// No description provided for @setDevicePassword.
  ///
  /// In de, this message translates to:
  /// **'Gerätepasswort festlegen'**
  String get setDevicePassword;

  /// No description provided for @removeDevicePassword.
  ///
  /// In de, this message translates to:
  /// **'Gerätepasswort entfernen'**
  String get removeDevicePassword;

  /// No description provided for @logout.
  ///
  /// In de, this message translates to:
  /// **'Abmelden'**
  String get logout;

  /// No description provided for @appVersion.
  ///
  /// In de, this message translates to:
  /// **'Cartarium {version}'**
  String appVersion(String version);

  /// No description provided for @serverVersion.
  ///
  /// In de, this message translates to:
  /// **'Server {version}'**
  String serverVersion(String version);

  /// No description provided for @licenses.
  ///
  /// In de, this message translates to:
  /// **'Lizenzen'**
  String get licenses;

  /// No description provided for @admin.
  ///
  /// In de, this message translates to:
  /// **'Admin'**
  String get admin;

  /// No description provided for @user.
  ///
  /// In de, this message translates to:
  /// **'Benutzer'**
  String get user;

  /// No description provided for @pages.
  ///
  /// In de, this message translates to:
  /// **'Seiten'**
  String get pages;

  /// No description provided for @addSession.
  ///
  /// In de, this message translates to:
  /// **'Lesesitzung nachtragen'**
  String get addSession;

  /// No description provided for @sessionMinutes.
  ///
  /// In de, this message translates to:
  /// **'Dauer in Minuten'**
  String get sessionMinutes;

  /// No description provided for @uploadNewVersion.
  ///
  /// In de, this message translates to:
  /// **'Neue Version hochladen'**
  String get uploadNewVersion;

  /// No description provided for @uploadNewVersionHint.
  ///
  /// In de, this message translates to:
  /// **'Ersetzt die Datei. Lesefortschritt, Regale und bearbeitete Metadaten bleiben erhalten.'**
  String get uploadNewVersionHint;

  /// No description provided for @tags.
  ///
  /// In de, this message translates to:
  /// **'Genres'**
  String get tags;

  /// No description provided for @mainSeries.
  ///
  /// In de, this message translates to:
  /// **'Hauptreihe'**
  String get mainSeries;

  /// No description provided for @addSeries.
  ///
  /// In de, this message translates to:
  /// **'Weitere Reihe'**
  String get addSeries;

  /// No description provided for @newCoverSelected.
  ///
  /// In de, this message translates to:
  /// **'Neues Cover wird übernommen'**
  String get newCoverSelected;

  /// No description provided for @usersHint.
  ///
  /// In de, this message translates to:
  /// **'Konten, Rechte, sichtbare Bibliotheken'**
  String get usersHint;

  /// No description provided for @duplicates.
  ///
  /// In de, this message translates to:
  /// **'Doppelte Bücher'**
  String get duplicates;

  /// No description provided for @duplicatesHint.
  ///
  /// In de, this message translates to:
  /// **'Gleiche ISBN oder gleicher Titel und Autor'**
  String get duplicatesHint;

  /// No description provided for @noDuplicates.
  ///
  /// In de, this message translates to:
  /// **'Keine Doppelten gefunden.'**
  String get noDuplicates;

  /// No description provided for @duplicateIsbn.
  ///
  /// In de, this message translates to:
  /// **'Gleiche ISBN'**
  String get duplicateIsbn;

  /// No description provided for @duplicateTitle.
  ///
  /// In de, this message translates to:
  /// **'Gleicher Titel und Autor'**
  String get duplicateTitle;

  /// No description provided for @serverSettings.
  ///
  /// In de, this message translates to:
  /// **'Server-Einstellungen'**
  String get serverSettings;

  /// No description provided for @serverSettingsHint.
  ///
  /// In de, this message translates to:
  /// **'Eingang, Benennung, E-Mail, Anmeldedienst'**
  String get serverSettingsHint;

  /// No description provided for @settingPublicUrl.
  ///
  /// In de, this message translates to:
  /// **'Öffentliche Adresse (für OIDC)'**
  String get settingPublicUrl;

  /// No description provided for @settingInbox.
  ///
  /// In de, this message translates to:
  /// **'Eingangsordner'**
  String get settingInbox;

  /// No description provided for @settingNaming.
  ///
  /// In de, this message translates to:
  /// **'Benennungsmuster'**
  String get settingNaming;

  /// No description provided for @settingSmtpUser.
  ///
  /// In de, this message translates to:
  /// **'SMTP-Benutzer'**
  String get settingSmtpUser;

  /// No description provided for @settingSmtpPassword.
  ///
  /// In de, this message translates to:
  /// **'SMTP-Passwort'**
  String get settingSmtpPassword;

  /// No description provided for @settingSmtpFrom.
  ///
  /// In de, this message translates to:
  /// **'Absender'**
  String get settingSmtpFrom;

  /// No description provided for @settingOidcLabel.
  ///
  /// In de, this message translates to:
  /// **'Beschriftung des Anmeldeknopfs'**
  String get settingOidcLabel;

  /// No description provided for @passwordKeepHint.
  ///
  /// In de, this message translates to:
  /// **'Leer lassen, um es nicht zu ändern'**
  String get passwordKeepHint;

  /// No description provided for @homeLibraries.
  ///
  /// In de, this message translates to:
  /// **'Auf der Startseite'**
  String get homeLibraries;

  /// No description provided for @security.
  ///
  /// In de, this message translates to:
  /// **'Sicherheit'**
  String get security;

  /// No description provided for @peek.
  ///
  /// In de, this message translates to:
  /// **'Reinschauen'**
  String get peek;

  /// No description provided for @peekHint.
  ///
  /// In de, this message translates to:
  /// **'Fortschritt wird nicht gespeichert'**
  String get peekHint;

  /// No description provided for @contents.
  ///
  /// In de, this message translates to:
  /// **'Inhalt'**
  String get contents;

  /// No description provided for @readerNoFile.
  ///
  /// In de, this message translates to:
  /// **'Für dieses Buch gibt es keine lesbare Datei.'**
  String get readerNoFile;

  /// No description provided for @readerFailed.
  ///
  /// In de, this message translates to:
  /// **'Das Buch konnte nicht geöffnet werden.'**
  String get readerFailed;

  /// No description provided for @track.
  ///
  /// In de, this message translates to:
  /// **'Teil {n}'**
  String track(int n);

  /// No description provided for @tracks.
  ///
  /// In de, this message translates to:
  /// **'Teile'**
  String get tracks;

  /// No description provided for @speed.
  ///
  /// In de, this message translates to:
  /// **'Geschwindigkeit'**
  String get speed;

  /// No description provided for @sleepTimer.
  ///
  /// In de, this message translates to:
  /// **'Schlaftimer'**
  String get sleepTimer;

  /// No description provided for @sleepMinutes.
  ///
  /// In de, this message translates to:
  /// **'{n} min'**
  String sleepMinutes(int n);

  /// No description provided for @sleepEndOfTrack.
  ///
  /// In de, this message translates to:
  /// **'Ende des Kapitels'**
  String get sleepEndOfTrack;

  /// No description provided for @sleepOff.
  ///
  /// In de, this message translates to:
  /// **'Timer aus'**
  String get sleepOff;

  /// No description provided for @sleepStopped.
  ///
  /// In de, this message translates to:
  /// **'Der Schlaftimer hat die Wiedergabe angehalten.'**
  String get sleepStopped;

  /// No description provided for @back30.
  ///
  /// In de, this message translates to:
  /// **'30 Sekunden zurück'**
  String get back30;

  /// No description provided for @forward30.
  ///
  /// In de, this message translates to:
  /// **'30 Sekunden vor'**
  String get forward30;

  /// No description provided for @previousTrack.
  ///
  /// In de, this message translates to:
  /// **'Voriger Teil'**
  String get previousTrack;

  /// No description provided for @nextTrack.
  ///
  /// In de, this message translates to:
  /// **'Nächster Teil'**
  String get nextTrack;

  /// No description provided for @play.
  ///
  /// In de, this message translates to:
  /// **'Abspielen'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In de, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @playerFailed.
  ///
  /// In de, this message translates to:
  /// **'Das Hörbuch konnte nicht abgespielt werden.'**
  String get playerFailed;

  /// No description provided for @saveOffline.
  ///
  /// In de, this message translates to:
  /// **'Offline speichern'**
  String get saveOffline;

  /// No description provided for @savedOffline.
  ///
  /// In de, this message translates to:
  /// **'Offline gespeichert'**
  String get savedOffline;

  /// No description provided for @removeOfflineQuestion.
  ///
  /// In de, this message translates to:
  /// **'Offline-Kopie von „{title}“ entfernen?'**
  String removeOfflineQuestion(String title);

  /// No description provided for @remove.
  ///
  /// In de, this message translates to:
  /// **'Entfernen'**
  String get remove;

  /// No description provided for @offlineBooks.
  ///
  /// In de, this message translates to:
  /// **'Offline gespeicherte Bücher'**
  String get offlineBooks;

  /// No description provided for @offlineTitle.
  ///
  /// In de, this message translates to:
  /// **'Offline'**
  String get offlineTitle;

  /// No description provided for @offlineBanner.
  ///
  /// In de, this message translates to:
  /// **'Der Server ist nicht erreichbar. Du siehst deine offline gespeicherten Bücher; der Lesestand wird beim nächsten Kontakt übertragen.'**
  String get offlineBanner;

  /// No description provided for @reconnect.
  ///
  /// In de, this message translates to:
  /// **'Erneut verbinden'**
  String get reconnect;

  /// No description provided for @offlineEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Bücher offline gespeichert. Auf der Seite eines Buches „Offline speichern“ wählen.'**
  String get offlineEmpty;

  /// No description provided for @offlineSize.
  ///
  /// In de, this message translates to:
  /// **'{count} Bücher · {size} auf diesem Gerät'**
  String offlineSize(int count, String size);

  /// No description provided for @logoutOffline.
  ///
  /// In de, this message translates to:
  /// **'Beim Abmelden werden auch die {count} offline gespeicherten Bücher von diesem Gerät gelöscht.'**
  String logoutOffline(int count);

  /// No description provided for @settingOfflineDays.
  ///
  /// In de, this message translates to:
  /// **'Offline-Bücher löschen nach … Tagen ohne Serverkontakt (0 = nie)'**
  String get settingOfflineDays;

  /// No description provided for @syncAppearance.
  ///
  /// In de, this message translates to:
  /// **'Darstellung auf allen Geräten synchronisieren'**
  String get syncAppearance;

  /// No description provided for @syncLanguage.
  ///
  /// In de, this message translates to:
  /// **'Sprache auf allen Geräten synchronisieren'**
  String get syncLanguage;

  /// No description provided for @markHeard.
  ///
  /// In de, this message translates to:
  /// **'Als gehört markieren'**
  String get markHeard;

  /// No description provided for @markUnheard.
  ///
  /// In de, this message translates to:
  /// **'Als ungehört markieren'**
  String get markUnheard;

  /// No description provided for @addListenSession.
  ///
  /// In de, this message translates to:
  /// **'Hörsitzung nachtragen'**
  String get addListenSession;

  /// No description provided for @sortAuthor.
  ///
  /// In de, this message translates to:
  /// **'Autor'**
  String get sortAuthor;

  /// No description provided for @sortPublished.
  ///
  /// In de, this message translates to:
  /// **'Erscheinungsdatum'**
  String get sortPublished;

  /// No description provided for @sortRecent.
  ///
  /// In de, this message translates to:
  /// **'Zuletzt gelesen'**
  String get sortRecent;

  /// No description provided for @sortProgress.
  ///
  /// In de, this message translates to:
  /// **'Lesefortschritt'**
  String get sortProgress;

  /// No description provided for @sortRating.
  ///
  /// In de, this message translates to:
  /// **'Bewertung'**
  String get sortRating;

  /// No description provided for @sortLength.
  ///
  /// In de, this message translates to:
  /// **'Länge'**
  String get sortLength;

  /// No description provided for @reverseOrder.
  ///
  /// In de, this message translates to:
  /// **'Reihenfolge umkehren'**
  String get reverseOrder;

  /// No description provided for @navSeries.
  ///
  /// In de, this message translates to:
  /// **'Reihen'**
  String get navSeries;

  /// No description provided for @navAuthors.
  ///
  /// In de, this message translates to:
  /// **'Autoren'**
  String get navAuthors;

  /// No description provided for @searchCatalogHint.
  ///
  /// In de, this message translates to:
  /// **'Namen suchen …'**
  String get searchCatalogHint;

  /// No description provided for @contentSection.
  ///
  /// In de, this message translates to:
  /// **'Inhalte'**
  String get contentSection;

  /// No description provided for @showComics.
  ///
  /// In de, this message translates to:
  /// **'Comics anzeigen'**
  String get showComics;

  /// No description provided for @showAudiobooks.
  ///
  /// In de, this message translates to:
  /// **'Hörbücher anzeigen'**
  String get showAudiobooks;

  /// No description provided for @expandLibraries.
  ///
  /// In de, this message translates to:
  /// **'Bibliotheken zeigen'**
  String get expandLibraries;

  /// No description provided for @collapseLibraries.
  ///
  /// In de, this message translates to:
  /// **'Bibliotheken ausblenden'**
  String get collapseLibraries;

  /// No description provided for @searchInBook.
  ///
  /// In de, this message translates to:
  /// **'Im Buch suchen'**
  String get searchInBook;

  /// No description provided for @searchHits.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Keine Treffer} =1{1 Treffer} other{{count} Treffer}}'**
  String searchHits(int count);

  /// No description provided for @addBookmark.
  ///
  /// In de, this message translates to:
  /// **'Lesezeichen setzen'**
  String get addBookmark;

  /// No description provided for @removeBookmark.
  ///
  /// In de, this message translates to:
  /// **'Lesezeichen entfernen'**
  String get removeBookmark;

  /// No description provided for @notesAndBookmarks.
  ///
  /// In de, this message translates to:
  /// **'Lesezeichen und Notizen'**
  String get notesAndBookmarks;

  /// No description provided for @readerSettings.
  ///
  /// In de, this message translates to:
  /// **'Darstellung'**
  String get readerSettings;

  /// No description provided for @previousPage.
  ///
  /// In de, this message translates to:
  /// **'Vorige Seite'**
  String get previousPage;

  /// No description provided for @nextPage.
  ///
  /// In de, this message translates to:
  /// **'Nächste Seite'**
  String get nextPage;

  /// No description provided for @highlight.
  ///
  /// In de, this message translates to:
  /// **'Markieren'**
  String get highlight;

  /// No description provided for @addNote.
  ///
  /// In de, this message translates to:
  /// **'Notiz'**
  String get addNote;

  /// No description provided for @noNotesYet.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Lesezeichen oder Markierungen. Text markieren, um eine Stelle hervorzuheben.'**
  String get noNotesYet;

  /// No description provided for @bookmarks.
  ///
  /// In de, this message translates to:
  /// **'Lesezeichen'**
  String get bookmarks;

  /// No description provided for @highlightsAndNotes.
  ///
  /// In de, this message translates to:
  /// **'Markierungen und Notizen'**
  String get highlightsAndNotes;

  /// No description provided for @note.
  ///
  /// In de, this message translates to:
  /// **'Notiz'**
  String get note;

  /// No description provided for @pageTurn.
  ///
  /// In de, this message translates to:
  /// **'Umblättern'**
  String get pageTurn;

  /// No description provided for @pageTurnBoth.
  ///
  /// In de, this message translates to:
  /// **'Tippen und Wischen'**
  String get pageTurnBoth;

  /// No description provided for @pageTurnTap.
  ///
  /// In de, this message translates to:
  /// **'Nur Tippen'**
  String get pageTurnTap;

  /// No description provided for @pageTurnSwipe.
  ///
  /// In de, this message translates to:
  /// **'Nur Wischen'**
  String get pageTurnSwipe;

  /// No description provided for @readerTheme.
  ///
  /// In de, this message translates to:
  /// **'Farben'**
  String get readerTheme;

  /// No description provided for @themeApp.
  ///
  /// In de, this message translates to:
  /// **'Wie App'**
  String get themeApp;

  /// No description provided for @themeSepia.
  ///
  /// In de, this message translates to:
  /// **'Sepia'**
  String get themeSepia;

  /// No description provided for @themeGray.
  ///
  /// In de, this message translates to:
  /// **'Grau'**
  String get themeGray;

  /// No description provided for @themeBlack.
  ///
  /// In de, this message translates to:
  /// **'Schwarz'**
  String get themeBlack;

  /// No description provided for @layout.
  ///
  /// In de, this message translates to:
  /// **'Anordnung'**
  String get layout;

  /// No description provided for @layoutPages.
  ///
  /// In de, this message translates to:
  /// **'Seiten'**
  String get layoutPages;

  /// No description provided for @layoutScroll.
  ///
  /// In de, this message translates to:
  /// **'Fließtext'**
  String get layoutScroll;

  /// No description provided for @fontSizeLabel.
  ///
  /// In de, this message translates to:
  /// **'Schriftgröße'**
  String get fontSizeLabel;

  /// No description provided for @fontLabel.
  ///
  /// In de, this message translates to:
  /// **'Schrift'**
  String get fontLabel;

  /// No description provided for @fontBook.
  ///
  /// In de, this message translates to:
  /// **'Wie im Buch'**
  String get fontBook;

  /// No description provided for @fontSerif.
  ///
  /// In de, this message translates to:
  /// **'Serifen'**
  String get fontSerif;

  /// No description provided for @fontSans.
  ///
  /// In de, this message translates to:
  /// **'Ohne Serifen'**
  String get fontSans;

  /// No description provided for @lineHeightLabel.
  ///
  /// In de, this message translates to:
  /// **'Zeilenabstand'**
  String get lineHeightLabel;

  /// No description provided for @pageWidth.
  ///
  /// In de, this message translates to:
  /// **'Textbreite'**
  String get pageWidth;

  /// No description provided for @widthNarrow.
  ///
  /// In de, this message translates to:
  /// **'Schmal'**
  String get widthNarrow;

  /// No description provided for @widthMedium.
  ///
  /// In de, this message translates to:
  /// **'Mittel'**
  String get widthMedium;

  /// No description provided for @widthWide.
  ///
  /// In de, this message translates to:
  /// **'Breit'**
  String get widthWide;

  /// No description provided for @twoColumns.
  ///
  /// In de, this message translates to:
  /// **'Zwei Spalten'**
  String get twoColumns;

  /// No description provided for @twoColumnsHint.
  ///
  /// In de, this message translates to:
  /// **'Auf breiten Bildschirmen wie ein aufgeschlagenes Buch'**
  String get twoColumnsHint;

  /// No description provided for @justify.
  ///
  /// In de, this message translates to:
  /// **'Blocksatz'**
  String get justify;

  /// No description provided for @hyphenate.
  ///
  /// In de, this message translates to:
  /// **'Silbentrennung'**
  String get hyphenate;

  /// No description provided for @chapters.
  ///
  /// In de, this message translates to:
  /// **'Kapitel'**
  String get chapters;

  /// No description provided for @bookmarkAdded.
  ///
  /// In de, this message translates to:
  /// **'Lesezeichen gesetzt'**
  String get bookmarkAdded;

  /// No description provided for @noBookmarksYet.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Lesezeichen.'**
  String get noBookmarksYet;

  /// No description provided for @pickFoldersHint.
  ///
  /// In de, this message translates to:
  /// **'Ordner anhaken, die eine eigene Bibliothek werden sollen. Mit dem Pfeil geht es in Unterordner.'**
  String get pickFoldersHint;

  /// No description provided for @folderUp.
  ///
  /// In de, this message translates to:
  /// **'Eine Ebene höher'**
  String get folderUp;

  /// No description provided for @openFolder.
  ///
  /// In de, this message translates to:
  /// **'Ordner öffnen'**
  String get openFolder;

  /// No description provided for @noSubfolders.
  ///
  /// In de, this message translates to:
  /// **'Keine Unterordner'**
  String get noSubfolders;

  /// No description provided for @newLibraries.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 neue Bibliothek – Name:} other{{count} neue Bibliotheken – Namen:}}'**
  String newLibraries(int count);

  /// No description provided for @enterPath.
  ///
  /// In de, this message translates to:
  /// **'Pfad eingeben'**
  String get enterPath;

  /// No description provided for @path.
  ///
  /// In de, this message translates to:
  /// **'Pfad'**
  String get path;

  /// No description provided for @err_books_root_missing.
  ///
  /// In de, this message translates to:
  /// **'Der Bücherordner des Servers wurde nicht gefunden. Pfad bitte von Hand eingeben.'**
  String get err_books_root_missing;

  /// No description provided for @err_path_outside_books.
  ///
  /// In de, this message translates to:
  /// **'Dieser Ordner liegt außerhalb des Bücherordners.'**
  String get err_path_outside_books;

  /// No description provided for @inbox.
  ///
  /// In de, this message translates to:
  /// **'Eingang'**
  String get inbox;

  /// No description provided for @inboxHint.
  ///
  /// In de, this message translates to:
  /// **'Neue Dateien hochladen, Metadaten suchen und übernehmen'**
  String get inboxHint;

  /// No description provided for @uploadToInbox.
  ///
  /// In de, this message translates to:
  /// **'Dateien hochladen'**
  String get uploadToInbox;

  /// No description provided for @inboxEmpty.
  ///
  /// In de, this message translates to:
  /// **'Der Eingang ist leer.'**
  String get inboxEmpty;

  /// No description provided for @importInto.
  ///
  /// In de, this message translates to:
  /// **'In welche Bibliothek?'**
  String get importInto;

  /// No description provided for @importToLibrary.
  ///
  /// In de, this message translates to:
  /// **'Übernehmen'**
  String get importToLibrary;

  /// No description provided for @imported.
  ///
  /// In de, this message translates to:
  /// **'In „{library}“ übernommen'**
  String imported(String library);

  /// No description provided for @importAs.
  ///
  /// In de, this message translates to:
  /// **'Wird übernommen als: {title}'**
  String importAs(String title);

  /// No description provided for @deleteInboxItem.
  ///
  /// In de, this message translates to:
  /// **'„{path}“ endgültig aus dem Eingang löschen?'**
  String deleteInboxItem(String path);

  /// No description provided for @uploaded.
  ///
  /// In de, this message translates to:
  /// **'„{name}“ hochgeladen'**
  String uploaded(String name);

  /// No description provided for @err_inbox_not_configured.
  ///
  /// In de, this message translates to:
  /// **'Es ist kein Eingangsordner eingestellt (Server-Einstellungen).'**
  String get err_inbox_not_configured;

  /// No description provided for @err_inbox_item_not_found.
  ///
  /// In de, this message translates to:
  /// **'Dieser Eintrag ist nicht mehr im Eingang.'**
  String get err_inbox_item_not_found;

  /// No description provided for @err_import_failed.
  ///
  /// In de, this message translates to:
  /// **'Die Datei konnte nicht verschoben werden.'**
  String get err_import_failed;

  /// No description provided for @err_upload_failed.
  ///
  /// In de, this message translates to:
  /// **'Das Hochladen ist fehlgeschlagen.'**
  String get err_upload_failed;

  /// No description provided for @err_library_not_found.
  ///
  /// In de, this message translates to:
  /// **'Die Bibliothek gibt es nicht mehr.'**
  String get err_library_not_found;

  /// No description provided for @settingsGeneral.
  ///
  /// In de, this message translates to:
  /// **'Allgemein'**
  String get settingsGeneral;

  /// No description provided for @settingsGeneralHint.
  ///
  /// In de, this message translates to:
  /// **'Adresse des Servers und Regeln für offline gespeicherte Bücher.'**
  String get settingsGeneralHint;

  /// No description provided for @settingsInboxNaming.
  ///
  /// In de, this message translates to:
  /// **'Eingang und Benennung'**
  String get settingsInboxNaming;

  /// No description provided for @settingsInboxHint.
  ///
  /// In de, this message translates to:
  /// **'Wohin neue Dateien kommen und wie sie abgelegt werden.'**
  String get settingsInboxHint;

  /// No description provided for @settingsEmail.
  ///
  /// In de, this message translates to:
  /// **'E-Mail'**
  String get settingsEmail;

  /// No description provided for @settingsEmailHint.
  ///
  /// In de, this message translates to:
  /// **'Damit verschickt Cartarium Bücher an E-Reader.'**
  String get settingsEmailHint;

  /// No description provided for @settingsLogin.
  ///
  /// In de, this message translates to:
  /// **'Anmeldedienst'**
  String get settingsLogin;

  /// No description provided for @settingsLoginHint.
  ///
  /// In de, this message translates to:
  /// **'Anmelden über OIDC, z. B. Authentik oder Authelia.'**
  String get settingsLoginHint;

  /// No description provided for @statusConfigured.
  ///
  /// In de, this message translates to:
  /// **'eingerichtet'**
  String get statusConfigured;

  /// No description provided for @statusOff.
  ///
  /// In de, this message translates to:
  /// **'aus'**
  String get statusOff;

  /// No description provided for @statusOpen.
  ///
  /// In de, this message translates to:
  /// **'offen'**
  String get statusOpen;

  /// No description provided for @unsavedTitle.
  ///
  /// In de, this message translates to:
  /// **'Änderungen speichern?'**
  String get unsavedTitle;

  /// No description provided for @unsavedText.
  ///
  /// In de, this message translates to:
  /// **'Die Änderungen unter „{section}“ sind noch nicht gespeichert.'**
  String unsavedText(String section);

  /// No description provided for @discard.
  ///
  /// In de, this message translates to:
  /// **'Verwerfen'**
  String get discard;

  /// No description provided for @saveAndContinue.
  ///
  /// In de, this message translates to:
  /// **'Speichern und weiter'**
  String get saveAndContinue;

  /// No description provided for @unsavedChanges.
  ///
  /// In de, this message translates to:
  /// **'Ungespeicherte Änderungen'**
  String get unsavedChanges;
}

class _LDelegate extends LocalizationsDelegate<L> {
  const _LDelegate();

  @override
  Future<L> load(Locale locale) {
    return SynchronousFuture<L>(lookupL(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_LDelegate old) => false;
}

L lookupL(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return LDe();
    case 'en':
      return LEn();
  }

  throw FlutterError(
    'L.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
