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

  /// No description provided for @aboutCoffee.
  ///
  /// In de, this message translates to:
  /// **'Wenn du das Projekt unterstützen willst, freue ich mich über einen Kaffee. Cartarium bleibt kostenlos und freie Software.'**
  String get aboutCoffee;

  /// No description provided for @aboutLicence.
  ///
  /// In de, this message translates to:
  /// **'Freie Software unter der GNU Affero General Public License, Version 3 oder neuer.'**
  String get aboutLicence;

  /// No description provided for @aboutSource.
  ///
  /// In de, this message translates to:
  /// **'Quellcode'**
  String get aboutSource;

  /// No description provided for @aboutReport.
  ///
  /// In de, this message translates to:
  /// **'Problem melden'**
  String get aboutReport;

  /// No description provided for @aboutNotesTitle.
  ///
  /// In de, this message translates to:
  /// **'Zweckbestimmung und Hinweise'**
  String get aboutNotesTitle;

  /// No description provided for @aboutNote1Title.
  ///
  /// In de, this message translates to:
  /// **'1. Wofür Cartarium gedacht ist.'**
  String get aboutNote1Title;

  /// No description provided for @aboutNote1Text.
  ///
  /// In de, this message translates to:
  /// **'Deine eigene Bibliothek mit E-Books, Comics, Hörbüchern und Hörspielen auf deinem eigenen Server – zum Lesen und Hören in der App und im Browser.'**
  String get aboutNote1Text;

  /// No description provided for @aboutNote2Title.
  ///
  /// In de, this message translates to:
  /// **'2. Was Cartarium nicht macht.'**
  String get aboutNote2Title;

  /// No description provided for @aboutNote2Text.
  ///
  /// In de, this message translates to:
  /// **'Es beschafft keine Bücher, entfernt keinen Kopierschutz und schickt keine Daten an den Entwickler.'**
  String get aboutNote2Text;

  /// No description provided for @aboutNote3Title.
  ///
  /// In de, this message translates to:
  /// **'3. Deine Dateien.'**
  String get aboutNote3Title;

  /// No description provided for @aboutNote3Text.
  ///
  /// In de, this message translates to:
  /// **'Metadaten schreibt der Server nur auf Wunsch in die Buchdateien, und zwar über eine geprüfte Kopie. Cartarium ersetzt keine Datensicherung.'**
  String get aboutNote3Text;

  /// No description provided for @aboutNote4Title.
  ///
  /// In de, this message translates to:
  /// **'4. Betrieb.'**
  String get aboutNote4Title;

  /// No description provided for @aboutNote4Text.
  ///
  /// In de, this message translates to:
  /// **'Gedacht für das Heimnetz oder den Zugriff per VPN. Wer den Server direkt aus dem Internet erreichbar macht, ist selbst für Absicherung und Updates verantwortlich.'**
  String get aboutNote4Text;

  /// No description provided for @aboutNote5Title.
  ///
  /// In de, this message translates to:
  /// **'5. Daten sichern.'**
  String get aboutNote5Title;

  /// No description provided for @aboutNote5Text.
  ///
  /// In de, this message translates to:
  /// **'Den Datenordner des Servers mit der nächtlichen Sicherung und deine Bücher regelmäßig zusätzlich auf einem anderen Datenträger sichern.'**
  String get aboutNote5Text;

  /// No description provided for @aboutNote6Title.
  ///
  /// In de, this message translates to:
  /// **'6. Open Source.'**
  String get aboutNote6Title;

  /// No description provided for @aboutNote6Text.
  ///
  /// In de, this message translates to:
  /// **'Kostenlos und außerhalb einer Geschäftstätigkeit bereitgestellt; der Quellcode ist öffentlich.'**
  String get aboutNote6Text;

  /// No description provided for @aboutNote7Title.
  ///
  /// In de, this message translates to:
  /// **'7. Updates.'**
  String get aboutNote7Title;

  /// No description provided for @aboutNote7Text.
  ///
  /// In de, this message translates to:
  /// **'Fehlerbehebungen und Sicherheits-Updates nach Möglichkeit. Bitte immer die aktuelle Version nutzen.'**
  String get aboutNote7Text;

  /// No description provided for @aboutNote8Title.
  ///
  /// In de, this message translates to:
  /// **'8. Kontakt.'**
  String get aboutNote8Title;

  /// No description provided for @aboutNote8Text.
  ///
  /// In de, this message translates to:
  /// **'Fehler und Sicherheitslücken bitte über „Problem melden“ auf GitHub melden.'**
  String get aboutNote8Text;

  /// No description provided for @privacyTitle.
  ///
  /// In de, this message translates to:
  /// **'Datenschutz'**
  String get privacyTitle;

  /// No description provided for @zoomFitHeight.
  ///
  /// In de, this message translates to:
  /// **'Seitenhöhe'**
  String get zoomFitHeight;

  /// No description provided for @spreadCover.
  ///
  /// In de, this message translates to:
  /// **'Titelseite einzeln'**
  String get spreadCover;

  /// No description provided for @spreadCoverHint.
  ///
  /// In de, this message translates to:
  /// **'Wie im gedruckten Buch; aus: Seite 1 und 2 nebeneinander'**
  String get spreadCoverHint;

  /// No description provided for @rtlLabel.
  ///
  /// In de, this message translates to:
  /// **'Von rechts nach links'**
  String get rtlLabel;

  /// No description provided for @rtlHint.
  ///
  /// In de, this message translates to:
  /// **'Leserichtung für Manga'**
  String get rtlHint;

  /// No description provided for @slideshowInterval.
  ///
  /// In de, this message translates to:
  /// **'Diashow: Sekunden je Seite'**
  String get slideshowInterval;

  /// No description provided for @slideshowStart.
  ///
  /// In de, this message translates to:
  /// **'Diashow starten'**
  String get slideshowStart;

  /// No description provided for @slideshowStop.
  ///
  /// In de, this message translates to:
  /// **'Diashow beenden'**
  String get slideshowStop;

  /// No description provided for @columnsLabel.
  ///
  /// In de, this message translates to:
  /// **'Spalten auf breiten Bildschirmen'**
  String get columnsLabel;

  /// No description provided for @columnGap.
  ///
  /// In de, this message translates to:
  /// **'Abstand zwischen den Spalten'**
  String get columnGap;

  /// No description provided for @gapNarrow.
  ///
  /// In de, this message translates to:
  /// **'Schmal'**
  String get gapNarrow;

  /// No description provided for @gapMedium.
  ///
  /// In de, this message translates to:
  /// **'Mittel'**
  String get gapMedium;

  /// No description provided for @gapWide.
  ///
  /// In de, this message translates to:
  /// **'Breit'**
  String get gapWide;

  /// No description provided for @copyText.
  ///
  /// In de, this message translates to:
  /// **'Kopieren'**
  String get copyText;

  /// No description provided for @copied.
  ///
  /// In de, this message translates to:
  /// **'Kopiert'**
  String get copied;

  /// No description provided for @bookInfo.
  ///
  /// In de, this message translates to:
  /// **'Über dieses Buch'**
  String get bookInfo;

  /// No description provided for @dragToReorder.
  ///
  /// In de, this message translates to:
  /// **'Ziehen zum Verschieben'**
  String get dragToReorder;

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

  /// No description provided for @errorApp.
  ///
  /// In de, this message translates to:
  /// **'In der App ist ein unerwarteter Fehler aufgetreten. Bitte versuche es noch einmal.'**
  String get errorApp;

  /// No description provided for @errorAppWeb.
  ///
  /// In de, this message translates to:
  /// **'In der App ist ein unerwarteter Fehler aufgetreten. Einzelheiten stehen in der Konsole des Browsers (F12).'**
  String get errorAppWeb;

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

  /// No description provided for @err_email_failed.
  ///
  /// In de, this message translates to:
  /// **'Die Mail ging nicht raus. Prüfe SMTP-Server, Port, Benutzer und Passwort.'**
  String get err_email_failed;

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
  /// **'z. B. 192.168.178.30:6060 oder https://buecher.example.org'**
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

  /// No description provided for @sendTestMail.
  ///
  /// In de, this message translates to:
  /// **'Test-Mail senden'**
  String get sendTestMail;

  /// No description provided for @testMailSent.
  ///
  /// In de, this message translates to:
  /// **'Test-Mail verschickt. Schau in dein Postfach.'**
  String get testMailSent;

  /// No description provided for @hideEbooks.
  ///
  /// In de, this message translates to:
  /// **'E-Books ausblenden'**
  String get hideEbooks;

  /// No description provided for @hideComics.
  ///
  /// In de, this message translates to:
  /// **'Comics ausblenden'**
  String get hideComics;

  /// No description provided for @hideAudiobooks.
  ///
  /// In de, this message translates to:
  /// **'Hörbücher ausblenden'**
  String get hideAudiobooks;

  /// No description provided for @hideKindsLast.
  ///
  /// In de, this message translates to:
  /// **'Eine Art bleibt immer sichtbar. PDFs zählen zu den E-Books.'**
  String get hideKindsLast;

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
  /// **'Lese-Einstellungen'**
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

  /// No description provided for @readingSection.
  ///
  /// In de, this message translates to:
  /// **'Lesen'**
  String get readingSection;

  /// No description provided for @readerSettingsHint.
  ///
  /// In de, this message translates to:
  /// **'Schrift, Größe, Farben, Blättern – gilt für alle Bücher'**
  String get readerSettingsHint;

  /// No description provided for @bookCache.
  ///
  /// In de, this message translates to:
  /// **'Zwischenspeicher'**
  String get bookCache;

  /// No description provided for @bookCacheUsed.
  ///
  /// In de, this message translates to:
  /// **'Zuletzt gelesene Bücher, belegt: {size}'**
  String bookCacheUsed(String size);

  /// No description provided for @cacheOff.
  ///
  /// In de, this message translates to:
  /// **'Aus'**
  String get cacheOff;

  /// No description provided for @clearCache.
  ///
  /// In de, this message translates to:
  /// **'Zwischenspeicher leeren'**
  String get clearCache;

  /// No description provided for @readerPerBook.
  ///
  /// In de, this message translates to:
  /// **'Nur für dieses Buch'**
  String get readerPerBook;

  /// No description provided for @readerPerBookOn.
  ///
  /// In de, this message translates to:
  /// **'Dieses Buch hat eigene Einstellungen'**
  String get readerPerBookOn;

  /// No description provided for @readerPerBookOff.
  ///
  /// In de, this message translates to:
  /// **'Es gelten die Einstellungen für alle Bücher'**
  String get readerPerBookOff;

  /// No description provided for @zoomLabel.
  ///
  /// In de, this message translates to:
  /// **'Zoom (PDF und Comics)'**
  String get zoomLabel;

  /// No description provided for @zoomFitPage.
  ///
  /// In de, this message translates to:
  /// **'Ganze Seite'**
  String get zoomFitPage;

  /// No description provided for @zoomFitWidth.
  ///
  /// In de, this message translates to:
  /// **'Seitenbreite'**
  String get zoomFitWidth;

  /// No description provided for @spreadLabel.
  ///
  /// In de, this message translates to:
  /// **'Doppelseiten'**
  String get spreadLabel;

  /// No description provided for @spreadHint.
  ///
  /// In de, this message translates to:
  /// **'Im Querformat zwei Seiten nebeneinander'**
  String get spreadHint;

  /// No description provided for @stripLabel.
  ///
  /// In de, this message translates to:
  /// **'Comics als Long-Strip'**
  String get stripLabel;

  /// No description provided for @stripHint.
  ///
  /// In de, this message translates to:
  /// **'Alle Seiten untereinander, zum Scrollen (Webtoon)'**
  String get stripHint;

  /// No description provided for @ownFonts.
  ///
  /// In de, this message translates to:
  /// **'Eigene Schriften'**
  String get ownFonts;

  /// No description provided for @uploadFont.
  ///
  /// In de, this message translates to:
  /// **'Schrift hochladen'**
  String get uploadFont;

  /// No description provided for @noFonts.
  ///
  /// In de, this message translates to:
  /// **'Noch keine eigenen Schriften. Lade TTF-, OTF- oder WOFF-Dateien hoch.'**
  String get noFonts;

  /// No description provided for @deleteFontConfirm.
  ///
  /// In de, this message translates to:
  /// **'Schrift „{name}“ löschen?'**
  String deleteFontConfirm(String name);

  /// No description provided for @err_unsupported_font.
  ///
  /// In de, this message translates to:
  /// **'Das ist keine unterstützte Schriftdatei (TTF, OTF, WOFF, WOFF2).'**
  String get err_unsupported_font;

  /// No description provided for @err_font_not_found.
  ///
  /// In de, this message translates to:
  /// **'Diese Schrift gibt es nicht mehr.'**
  String get err_font_not_found;

  /// No description provided for @groupPersonal.
  ///
  /// In de, this message translates to:
  /// **'Persönlich'**
  String get groupPersonal;

  /// No description provided for @groupLibrary.
  ///
  /// In de, this message translates to:
  /// **'Bibliothek'**
  String get groupLibrary;

  /// No description provided for @groupServer.
  ///
  /// In de, this message translates to:
  /// **'Server'**
  String get groupServer;

  /// No description provided for @sectionAccount.
  ///
  /// In de, this message translates to:
  /// **'Konto'**
  String get sectionAccount;

  /// No description provided for @sectionAccountHint.
  ///
  /// In de, this message translates to:
  /// **'Passwort, Gerätepasswort, Abmelden'**
  String get sectionAccountHint;

  /// No description provided for @sectionView.
  ///
  /// In de, this message translates to:
  /// **'Ansicht'**
  String get sectionView;

  /// No description provided for @sectionViewHint.
  ///
  /// In de, this message translates to:
  /// **'Darstellung, Sprache, Inhalte, Startseite'**
  String get sectionViewHint;

  /// No description provided for @sectionDevice.
  ///
  /// In de, this message translates to:
  /// **'Dieses Gerät'**
  String get sectionDevice;

  /// No description provided for @sectionDeviceHint.
  ///
  /// In de, this message translates to:
  /// **'Zwischenspeicher und offline gespeicherte Bücher'**
  String get sectionDeviceHint;

  /// No description provided for @sectionLibrariesHint.
  ///
  /// In de, this message translates to:
  /// **'Ordner, Einlesen, neue Bibliotheken'**
  String get sectionLibrariesHint;

  /// No description provided for @sectionDuplicates.
  ///
  /// In de, this message translates to:
  /// **'Doppelte & Fehlende'**
  String get sectionDuplicates;

  /// No description provided for @sectionDuplicatesHint.
  ///
  /// In de, this message translates to:
  /// **'Gleiche Bücher und Bücher ohne Datei'**
  String get sectionDuplicatesHint;

  /// No description provided for @sectionMetadata.
  ///
  /// In de, this message translates to:
  /// **'Metadaten & Benennung'**
  String get sectionMetadata;

  /// No description provided for @sectionConnections.
  ///
  /// In de, this message translates to:
  /// **'Verbindungen'**
  String get sectionConnections;

  /// No description provided for @sectionConnectionsHint.
  ///
  /// In de, this message translates to:
  /// **'E-Mail und Anmeldedienst'**
  String get sectionConnectionsHint;

  /// No description provided for @sectionTasks.
  ///
  /// In de, this message translates to:
  /// **'Aufgaben & Protokoll'**
  String get sectionTasks;

  /// No description provided for @sectionTasksHint.
  ///
  /// In de, this message translates to:
  /// **'Laufende Scans und wer was geändert hat'**
  String get sectionTasksHint;

  /// No description provided for @sectionAbout.
  ///
  /// In de, this message translates to:
  /// **'Über'**
  String get sectionAbout;

  /// No description provided for @sectionAboutHint.
  ///
  /// In de, this message translates to:
  /// **'Version und Lizenzen'**
  String get sectionAboutHint;

  /// No description provided for @deviceWebHint.
  ///
  /// In de, this message translates to:
  /// **'Im Browser speichert Cartarium keine Bücher auf dem Gerät. Zwischenspeicher und Offline-Bücher gibt es in der App.'**
  String get deviceWebHint;

  /// No description provided for @runningTasks.
  ///
  /// In de, this message translates to:
  /// **'Laufende Aufgaben'**
  String get runningTasks;

  /// No description provided for @noRunningTasks.
  ///
  /// In de, this message translates to:
  /// **'Gerade läuft nichts'**
  String get noRunningTasks;

  /// No description provided for @scanningLibraries.
  ///
  /// In de, this message translates to:
  /// **'Wird eingelesen: {names}'**
  String scanningLibraries(String names);

  /// No description provided for @auditLog.
  ///
  /// In de, this message translates to:
  /// **'Protokoll'**
  String get auditLog;

  /// No description provided for @auditEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Einträge'**
  String get auditEmpty;

  /// No description provided for @loadMore.
  ///
  /// In de, this message translates to:
  /// **'Mehr laden'**
  String get loadMore;

  /// No description provided for @auditBookDelete.
  ///
  /// In de, this message translates to:
  /// **'Buch gelöscht'**
  String get auditBookDelete;

  /// No description provided for @auditFileReplaced.
  ///
  /// In de, this message translates to:
  /// **'Datei ersetzt'**
  String get auditFileReplaced;

  /// No description provided for @auditInboxDelete.
  ///
  /// In de, this message translates to:
  /// **'Aus Eingang gelöscht'**
  String get auditInboxDelete;

  /// No description provided for @auditInboxImport.
  ///
  /// In de, this message translates to:
  /// **'Aus Eingang übernommen'**
  String get auditInboxImport;

  /// No description provided for @auditMetadataEdit.
  ///
  /// In de, this message translates to:
  /// **'Metadaten geändert'**
  String get auditMetadataEdit;

  /// No description provided for @auditMissingIgnored.
  ///
  /// In de, this message translates to:
  /// **'Fehlende Bücher ignoriert'**
  String get auditMissingIgnored;

  /// No description provided for @auditOidcUser.
  ///
  /// In de, this message translates to:
  /// **'Benutzer über Anmeldedienst angelegt'**
  String get auditOidcUser;

  /// No description provided for @auditSettings.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen geändert'**
  String get auditSettings;

  /// No description provided for @auditUpload.
  ///
  /// In de, this message translates to:
  /// **'Hochgeladen'**
  String get auditUpload;

  /// No description provided for @sectionBackups.
  ///
  /// In de, this message translates to:
  /// **'Sicherungen'**
  String get sectionBackups;

  /// No description provided for @sectionBackupsHint.
  ///
  /// In de, this message translates to:
  /// **'Automatisch nachts und nach Änderungen'**
  String get sectionBackupsHint;

  /// No description provided for @backupsIntro.
  ///
  /// In de, this message translates to:
  /// **'Gesichert werden Benutzer, Einstellungen, Lesestände, Notizen und Regale. Die Bücher selbst liegen in deinen Bibliotheksordnern. Von jeder Art bleiben die letzten 7 Sicherungen.'**
  String get backupsIntro;

  /// No description provided for @backupNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt sichern'**
  String get backupNow;

  /// No description provided for @backupCreated.
  ///
  /// In de, this message translates to:
  /// **'Sicherung angelegt'**
  String get backupCreated;

  /// No description provided for @backupsEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Sicherungen'**
  String get backupsEmpty;

  /// No description provided for @backupRestore.
  ///
  /// In de, this message translates to:
  /// **'Zurückspielen'**
  String get backupRestore;

  /// No description provided for @backupRestoreConfirm.
  ///
  /// In de, this message translates to:
  /// **'Diese Sicherung beim nächsten Neustart des Servers zurückspielen? Alles, was seitdem geändert wurde, geht verloren. Der jetzige Stand wird vorher noch einmal gesichert.'**
  String get backupRestoreConfirm;

  /// No description provided for @backupRestoreStaged.
  ///
  /// In de, this message translates to:
  /// **'Vorgemerkt – wird beim nächsten Neustart des Servers eingespielt'**
  String get backupRestoreStaged;

  /// No description provided for @backupRestorePending.
  ///
  /// In de, this message translates to:
  /// **'Eine Sicherung wird beim nächsten Neustart des Servers zurückgespielt.'**
  String get backupRestorePending;

  /// No description provided for @backupRestoreCancelled.
  ///
  /// In de, this message translates to:
  /// **'Zurückspielen abgebrochen'**
  String get backupRestoreCancelled;

  /// No description provided for @backupNightly.
  ///
  /// In de, this message translates to:
  /// **'Nächtlich'**
  String get backupNightly;

  /// No description provided for @backupChange.
  ///
  /// In de, this message translates to:
  /// **'Nach Änderung'**
  String get backupChange;

  /// No description provided for @backupManual.
  ///
  /// In de, this message translates to:
  /// **'Von Hand'**
  String get backupManual;

  /// No description provided for @backupBeforeRestore.
  ///
  /// In de, this message translates to:
  /// **'Vor dem Zurückspielen'**
  String get backupBeforeRestore;

  /// No description provided for @auditBackupCreated.
  ///
  /// In de, this message translates to:
  /// **'Sicherung angelegt'**
  String get auditBackupCreated;

  /// No description provided for @auditBackupRestore.
  ///
  /// In de, this message translates to:
  /// **'Zurückspielen vorgemerkt'**
  String get auditBackupRestore;

  /// No description provided for @auditBackupCancel.
  ///
  /// In de, this message translates to:
  /// **'Zurückspielen abgebrochen'**
  String get auditBackupCancel;

  /// No description provided for @err_backup_not_found.
  ///
  /// In de, this message translates to:
  /// **'Diese Sicherung gibt es nicht mehr.'**
  String get err_backup_not_found;

  /// No description provided for @stopPlayback.
  ///
  /// In de, this message translates to:
  /// **'Wiedergabe beenden'**
  String get stopPlayback;

  /// No description provided for @sectionNames.
  ///
  /// In de, this message translates to:
  /// **'Autoren, Reihen & Genres'**
  String get sectionNames;

  /// No description provided for @sectionNamesHint.
  ///
  /// In de, this message translates to:
  /// **'Umbenennen und Doppelte zusammenführen'**
  String get sectionNamesHint;

  /// No description provided for @renameName.
  ///
  /// In de, this message translates to:
  /// **'Umbenennen'**
  String get renameName;

  /// No description provided for @renameNameHint.
  ///
  /// In de, this message translates to:
  /// **'Neuer Name'**
  String get renameNameHint;

  /// No description provided for @renamed.
  ///
  /// In de, this message translates to:
  /// **'Umbenannt'**
  String get renamed;

  /// No description provided for @namesSearch.
  ///
  /// In de, this message translates to:
  /// **'Suchen …'**
  String get namesSearch;

  /// No description provided for @namesIntro.
  ///
  /// In de, this message translates to:
  /// **'Gibt es den neuen Namen schon, werden beide zusammengeführt. Umbenannte Genres merkt sich der Server auch für Bücher, die später dazukommen.'**
  String get namesIntro;

  /// No description provided for @err_invalid_name.
  ///
  /// In de, this message translates to:
  /// **'Bitte einen Namen eingeben (höchstens 200 Zeichen).'**
  String get err_invalid_name;

  /// No description provided for @err_name_not_found.
  ///
  /// In de, this message translates to:
  /// **'Diesen Eintrag gibt es nicht mehr.'**
  String get err_name_not_found;

  /// No description provided for @auditNameRenamed.
  ///
  /// In de, this message translates to:
  /// **'Umbenannt'**
  String get auditNameRenamed;

  /// No description provided for @tabHistory.
  ///
  /// In de, this message translates to:
  /// **'Verlauf'**
  String get tabHistory;

  /// No description provided for @moreFromSeries.
  ///
  /// In de, this message translates to:
  /// **'Mehr aus „{series}“'**
  String moreFromSeries(String series);

  /// No description provided for @similarBooks.
  ///
  /// In de, this message translates to:
  /// **'Ähnliche Bücher'**
  String get similarBooks;

  /// No description provided for @deleteBook.
  ///
  /// In de, this message translates to:
  /// **'Buch löschen'**
  String get deleteBook;

  /// No description provided for @deleteBookConfirm.
  ///
  /// In de, this message translates to:
  /// **'„{title}“ samt Datei endgültig vom Server löschen? Das lässt sich nicht rückgängig machen.'**
  String deleteBookConfirm(String title);

  /// No description provided for @bookDeleted.
  ///
  /// In de, this message translates to:
  /// **'Buch gelöscht'**
  String get bookDeleted;

  /// No description provided for @yourRating.
  ///
  /// In de, this message translates to:
  /// **'Deine Bewertung'**
  String get yourRating;

  /// No description provided for @stars.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Stern} other{{count} Sterne}}'**
  String stars(int count);

  /// No description provided for @noSessions.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Sitzungen. Sitzungen ab einer Minute werden beim Lesen und Hören automatisch gespeichert.'**
  String get noSessions;

  /// No description provided for @sessionsTotal.
  ///
  /// In de, this message translates to:
  /// **'{count} Sitzungen · zusammen {time}'**
  String sessionsTotal(int count, String time);

  /// No description provided for @err_delete_failed.
  ///
  /// In de, this message translates to:
  /// **'Die Datei ließ sich nicht löschen. Bitte die Rechte des Bücherordners prüfen.'**
  String get err_delete_failed;

  /// No description provided for @notebook.
  ///
  /// In de, this message translates to:
  /// **'Notizbuch'**
  String get notebook;

  /// No description provided for @notebookHint.
  ///
  /// In de, this message translates to:
  /// **'Alle Markierungen, Notizen und Lesezeichen'**
  String get notebookHint;

  /// No description provided for @notebookEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Markierungen oder Notizen. Markiere im Leser eine Textstelle, dann erscheint sie hier.'**
  String get notebookEmpty;

  /// No description provided for @exportMarkdown.
  ///
  /// In de, this message translates to:
  /// **'Als Markdown herunterladen'**
  String get exportMarkdown;

  /// No description provided for @filters.
  ///
  /// In de, this message translates to:
  /// **'Filter'**
  String get filters;

  /// No description provided for @statusUnread.
  ///
  /// In de, this message translates to:
  /// **'Ungelesen'**
  String get statusUnread;

  /// No description provided for @statusReading.
  ///
  /// In de, this message translates to:
  /// **'Am Lesen'**
  String get statusReading;

  /// No description provided for @statusRead.
  ///
  /// In de, this message translates to:
  /// **'Gelesen'**
  String get statusRead;

  /// No description provided for @addTag.
  ///
  /// In de, this message translates to:
  /// **'Genre hinzufügen'**
  String get addTag;

  /// No description provided for @tagsAll.
  ///
  /// In de, this message translates to:
  /// **'Alle müssen passen'**
  String get tagsAll;

  /// No description provided for @tagsAny.
  ///
  /// In de, this message translates to:
  /// **'Eins reicht'**
  String get tagsAny;

  /// No description provided for @publishedBetween.
  ///
  /// In de, this message translates to:
  /// **'Erschienen'**
  String get publishedBetween;

  /// No description provided for @yearFrom.
  ///
  /// In de, this message translates to:
  /// **'Ab Jahr'**
  String get yearFrom;

  /// No description provided for @yearTo.
  ///
  /// In de, this message translates to:
  /// **'Bis Jahr'**
  String get yearTo;

  /// No description provided for @ratingAtLeast.
  ///
  /// In de, this message translates to:
  /// **'Eigene Bewertung mindestens'**
  String get ratingAtLeast;

  /// No description provided for @resetFilters.
  ///
  /// In de, this message translates to:
  /// **'Zurücksetzen'**
  String get resetFilters;

  /// No description provided for @apply.
  ///
  /// In de, this message translates to:
  /// **'Anwenden'**
  String get apply;

  /// No description provided for @viewOptions.
  ///
  /// In de, this message translates to:
  /// **'Ansicht anpassen'**
  String get viewOptions;

  /// No description provided for @cardSize.
  ///
  /// In de, this message translates to:
  /// **'Kartengröße'**
  String get cardSize;

  /// No description provided for @cardSmall.
  ///
  /// In de, this message translates to:
  /// **'Klein'**
  String get cardSmall;

  /// No description provided for @cardMedium.
  ///
  /// In de, this message translates to:
  /// **'Mittel'**
  String get cardMedium;

  /// No description provided for @cardLarge.
  ///
  /// In de, this message translates to:
  /// **'Groß'**
  String get cardLarge;

  /// No description provided for @collapseSeries.
  ///
  /// In de, this message translates to:
  /// **'Reihen zusammenfassen'**
  String get collapseSeries;

  /// No description provided for @seriesNumberOnCover.
  ///
  /// In de, this message translates to:
  /// **'Reihennummer auf dem Cover'**
  String get seriesNumberOnCover;

  /// No description provided for @randomBook.
  ///
  /// In de, this message translates to:
  /// **'Zufälliges Buch'**
  String get randomBook;

  /// No description provided for @seriesVolumes.
  ///
  /// In de, this message translates to:
  /// **'{count} Bände'**
  String seriesVolumes(int count);

  /// No description provided for @continueListening.
  ///
  /// In de, this message translates to:
  /// **'Weiterhören'**
  String get continueListening;

  /// No description provided for @recentlyFinished.
  ///
  /// In de, this message translates to:
  /// **'Zuletzt beendet'**
  String get recentlyFinished;

  /// No description provided for @randomPicks.
  ///
  /// In de, this message translates to:
  /// **'Zufällig entdeckt'**
  String get randomPicks;

  /// No description provided for @customizeHome.
  ///
  /// In de, this message translates to:
  /// **'Startseite anpassen'**
  String get customizeHome;

  /// No description provided for @customizeHomeHint.
  ///
  /// In de, this message translates to:
  /// **'Ein- und ausschalten, was auf der Startseite steht, und zum Ordnen ziehen. Gilt auf allen Geräten.'**
  String get customizeHomeHint;

  /// No description provided for @homeLibraryRow.
  ///
  /// In de, this message translates to:
  /// **'Neu in „{name}“'**
  String homeLibraryRow(String name);

  /// No description provided for @homeShelfRow.
  ///
  /// In de, this message translates to:
  /// **'Regal „{name}“'**
  String homeShelfRow(String name);

  /// No description provided for @wishlist.
  ///
  /// In de, this message translates to:
  /// **'Merkliste'**
  String get wishlist;

  /// No description provided for @wishlistHint.
  ///
  /// In de, this message translates to:
  /// **'Bücher, die du noch lesen möchtest'**
  String get wishlistHint;

  /// No description provided for @addToWishlist.
  ///
  /// In de, this message translates to:
  /// **'Merken'**
  String get addToWishlist;

  /// No description provided for @onWishlist.
  ///
  /// In de, this message translates to:
  /// **'Gemerkt'**
  String get onWishlist;

  /// No description provided for @wishlistAdded.
  ///
  /// In de, this message translates to:
  /// **'Auf die Merkliste gesetzt'**
  String get wishlistAdded;

  /// No description provided for @wishlistRemoved.
  ///
  /// In de, this message translates to:
  /// **'Von der Merkliste genommen'**
  String get wishlistRemoved;

  /// No description provided for @fieldLocked.
  ///
  /// In de, this message translates to:
  /// **'Gesperrt – Scan und Abgleich ändern das nicht'**
  String get fieldLocked;

  /// No description provided for @fieldLockedByEdit.
  ///
  /// In de, this message translates to:
  /// **'Von Hand geändert – wird beim Speichern gesperrt'**
  String get fieldLockedByEdit;

  /// No description provided for @fieldUnlocked.
  ///
  /// In de, this message translates to:
  /// **'Sperren'**
  String get fieldUnlocked;

  /// No description provided for @lockAll.
  ///
  /// In de, this message translates to:
  /// **'Alle sperren'**
  String get lockAll;

  /// No description provided for @unlockAll.
  ///
  /// In de, this message translates to:
  /// **'Alle entsperren'**
  String get unlockAll;

  /// No description provided for @locks.
  ///
  /// In de, this message translates to:
  /// **'Schlösser'**
  String get locks;

  /// No description provided for @lockAllConfirm.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{Alle Angaben dieses Buchs sperren?} other{Alle Angaben der {count} Bücher sperren?}} Scan und Abgleich ändern dann nichts mehr daran.'**
  String lockAllConfirm(int count);

  /// No description provided for @unlockAllConfirm.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{Alle Schlösser dieses Buchs öffnen?} other{Alle Schlösser der {count} Bücher öffnen?}} Scan und Abgleich dürfen die Angaben dann wieder ändern.'**
  String unlockAllConfirm(int count);

  /// No description provided for @locksAlreadySo.
  ///
  /// In de, this message translates to:
  /// **'Bei allen Büchern ist das schon so.'**
  String get locksAlreadySo;

  /// No description provided for @rereadLibrary.
  ///
  /// In de, this message translates to:
  /// **'Neu aus den Dateien einlesen'**
  String get rereadLibrary;

  /// No description provided for @rereadLibraryConfirm.
  ///
  /// In de, this message translates to:
  /// **'Alle Metadaten der Bibliothek „{name}“ neu aus den Dateien einlesen?\n\nDabei werden alle Schlösser dieser Bibliothek entfernt. Was in den Dateien steht, ersetzt die Angaben in Cartarium, auch von Hand Eingetragenes. Was nur in Cartarium steht, bleibt.'**
  String rereadLibraryConfirm(String name);

  /// No description provided for @rereadLibraryAction.
  ///
  /// In de, this message translates to:
  /// **'Neu einlesen'**
  String get rereadLibraryAction;

  /// No description provided for @coverLock.
  ///
  /// In de, this message translates to:
  /// **'Cover'**
  String get coverLock;

  /// No description provided for @lockHint.
  ///
  /// In de, this message translates to:
  /// **'Was du von Hand änderst, wird beim Speichern gesperrt (Schloss). Gesperrtes ändern weder der Scan noch der Abgleich.'**
  String get lockHint;

  /// No description provided for @applyMetadata.
  ///
  /// In de, this message translates to:
  /// **'Angaben übernehmen'**
  String get applyMetadata;

  /// No description provided for @applyAll.
  ///
  /// In de, this message translates to:
  /// **'Alle'**
  String get applyAll;

  /// No description provided for @applyMissing.
  ///
  /// In de, this message translates to:
  /// **'Nur fehlende'**
  String get applyMissing;

  /// No description provided for @cover.
  ///
  /// In de, this message translates to:
  /// **'Cover'**
  String get cover;

  /// No description provided for @err_provider_disabled.
  ///
  /// In de, this message translates to:
  /// **'Diese Metadatenquelle ist abgeschaltet.'**
  String get err_provider_disabled;

  /// No description provided for @err_provider_not_configured.
  ///
  /// In de, this message translates to:
  /// **'Für diese Metadatenquelle fehlt der Schlüssel in den Server-Einstellungen.'**
  String get err_provider_not_configured;

  /// No description provided for @autoReadSection.
  ///
  /// In de, this message translates to:
  /// **'Automatisch als gelesen markieren'**
  String get autoReadSection;

  /// No description provided for @autoReadAt.
  ///
  /// In de, this message translates to:
  /// **'E-Books und Comics ab {percent} %'**
  String autoReadAt(int percent);

  /// No description provided for @autoHeardAt.
  ///
  /// In de, this message translates to:
  /// **'Hörbücher ab {percent} %'**
  String autoHeardAt(int percent);

  /// No description provided for @settingsSources.
  ///
  /// In de, this message translates to:
  /// **'Metadatenquellen'**
  String get settingsSources;

  /// No description provided for @settingsSourcesHint.
  ///
  /// In de, this message translates to:
  /// **'Welche Quellen bei „Metadaten suchen“ zur Wahl stehen. Open Library, Deutsche Nationalbibliothek und Audible brauchen keinen Schlüssel. Hardcover und Comic Vine brauchen einen kostenlosen Schlüssel von der jeweiligen Website; für Google Books ist er freiwillig, ohne findet Google aber oft nichts.'**
  String get settingsSourcesHint;

  /// No description provided for @settingHardcover.
  ///
  /// In de, this message translates to:
  /// **'Hardcover-Token (hardcover.app/account/api)'**
  String get settingHardcover;

  /// No description provided for @settingComicVine.
  ///
  /// In de, this message translates to:
  /// **'Comic-Vine-Schlüssel (comicvine.gamespot.com/api)'**
  String get settingComicVine;

  /// No description provided for @settingGoogleKey.
  ///
  /// In de, this message translates to:
  /// **'Google-Books-Schlüssel (freiwillig)'**
  String get settingGoogleKey;

  /// No description provided for @statistics.
  ///
  /// In de, this message translates to:
  /// **'Statistik'**
  String get statistics;

  /// No description provided for @statisticsHint.
  ///
  /// In de, this message translates to:
  /// **'Lesezeit, beendete Bücher, Zahlen der Bibliothek'**
  String get statisticsHint;

  /// No description provided for @statsYou.
  ///
  /// In de, this message translates to:
  /// **'Du'**
  String get statsYou;

  /// No description provided for @statsTime.
  ///
  /// In de, this message translates to:
  /// **'Lese- und Hörzeit'**
  String get statsTime;

  /// No description provided for @statsSessions.
  ///
  /// In de, this message translates to:
  /// **'Sitzungen'**
  String get statsSessions;

  /// No description provided for @statsFinished.
  ///
  /// In de, this message translates to:
  /// **'Beendet'**
  String get statsFinished;

  /// No description provided for @statsInProgress.
  ///
  /// In de, this message translates to:
  /// **'Angefangen'**
  String get statsInProgress;

  /// No description provided for @statsLast30.
  ///
  /// In de, this message translates to:
  /// **'Letzte 30 Tage'**
  String get statsLast30;

  /// No description provided for @statsLibrary.
  ///
  /// In de, this message translates to:
  /// **'Bibliothek'**
  String get statsLibrary;

  /// No description provided for @statsBooks.
  ///
  /// In de, this message translates to:
  /// **'Bücher gesamt'**
  String get statsBooks;

  /// No description provided for @statsSize.
  ///
  /// In de, this message translates to:
  /// **'Speicherplatz'**
  String get statsSize;

  /// No description provided for @statsListening.
  ///
  /// In de, this message translates to:
  /// **'Hörbücher gesamt'**
  String get statsListening;

  /// No description provided for @blockedTags.
  ///
  /// In de, this message translates to:
  /// **'Gesperrte Genres'**
  String get blockedTags;

  /// No description provided for @blockedTagsHint.
  ///
  /// In de, this message translates to:
  /// **'Kommagetrennt, z. B. „Horror, Erotik“. Bücher mit diesen Genres sieht der Benutzer nicht.'**
  String get blockedTagsHint;

  /// No description provided for @ownEmail.
  ///
  /// In de, this message translates to:
  /// **'E-Mail-Adresse'**
  String get ownEmail;

  /// No description provided for @ownEmailHint.
  ///
  /// In de, this message translates to:
  /// **'Nicht hinterlegt – Vorschlag beim Senden an den eReader'**
  String get ownEmailHint;

  /// No description provided for @err_invalid_email.
  ///
  /// In de, this message translates to:
  /// **'Bitte eine gültige E-Mail-Adresse eingeben.'**
  String get err_invalid_email;

  /// No description provided for @settingMaxUpload.
  ///
  /// In de, this message translates to:
  /// **'Größte Datei beim Hochladen in MB (leer = 2048)'**
  String get settingMaxUpload;

  /// No description provided for @orderNavigation.
  ///
  /// In de, this message translates to:
  /// **'Menü anpassen'**
  String get orderNavigation;

  /// No description provided for @statusNew.
  ///
  /// In de, this message translates to:
  /// **'{count} neu'**
  String statusNew(int count);

  /// No description provided for @statusMissing.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 fehlt} other{{count} fehlen}}'**
  String statusMissing(int count);

  /// No description provided for @statusRestorePending.
  ///
  /// In de, this message translates to:
  /// **'Neustart nötig'**
  String get statusRestorePending;

  /// No description provided for @err_network_not_allowed.
  ///
  /// In de, this message translates to:
  /// **'Der Server nimmt nur Anmeldungen aus dem Heimnetz oder per VPN an.'**
  String get err_network_not_allowed;

  /// No description provided for @readerLoading.
  ///
  /// In de, this message translates to:
  /// **'Buch wird geladen'**
  String get readerLoading;

  /// No description provided for @readerLoaded.
  ///
  /// In de, this message translates to:
  /// **'{received} von {total}'**
  String readerLoaded(String received, String total);

  /// No description provided for @pdfStripLabel.
  ///
  /// In de, this message translates to:
  /// **'PDFs senkrecht scrollen'**
  String get pdfStripLabel;

  /// No description provided for @pdfStripHint.
  ///
  /// In de, this message translates to:
  /// **'Alle Seiten untereinander statt seitenweise blättern'**
  String get pdfStripHint;

  /// No description provided for @libraryOverlapItem.
  ///
  /// In de, this message translates to:
  /// **'„{folder}“ überschneidet sich mit „{library}“'**
  String libraryOverlapItem(String folder, String library);

  /// No description provided for @libraryOverlapConfirm.
  ///
  /// In de, this message translates to:
  /// **'Bücher in diesen Ordnern würden doppelt eingelesen, weil ein Ordner im anderen liegt:\n\n{list}\n\nTrotzdem anlegen?'**
  String libraryOverlapConfirm(String list);

  /// No description provided for @libraryOverlapAction.
  ///
  /// In de, this message translates to:
  /// **'Trotzdem anlegen'**
  String get libraryOverlapAction;

  /// No description provided for @libraryOverlapCard.
  ///
  /// In de, this message translates to:
  /// **'Überschneidet sich mit „{library}“: Bücher erscheinen doppelt'**
  String libraryOverlapCard(String library);

  /// No description provided for @scanWaiting.
  ///
  /// In de, this message translates to:
  /// **'Wartet'**
  String get scanWaiting;

  /// No description provided for @matchTitle.
  ///
  /// In de, this message translates to:
  /// **'Online abgleichen'**
  String get matchTitle;

  /// No description provided for @matchByTitle.
  ///
  /// In de, this message translates to:
  /// **'Titel + Autor'**
  String get matchByTitle;

  /// No description provided for @matchSourceNoKey.
  ///
  /// In de, this message translates to:
  /// **'{name} · Schlüssel fehlt'**
  String matchSourceNoKey(String name);

  /// No description provided for @matchNoSources.
  ///
  /// In de, this message translates to:
  /// **'Keine Metadatenquelle eingerichtet oder ausgewählt.'**
  String get matchNoSources;

  /// No description provided for @matchSummary.
  ///
  /// In de, this message translates to:
  /// **'{hits} Treffer aus {sources} Quellen, {merged} doppelte zusammengefasst'**
  String matchSummary(int hits, int sources, int merged);

  /// No description provided for @back.
  ///
  /// In de, this message translates to:
  /// **'Zurück'**
  String get back;

  /// No description provided for @previous.
  ///
  /// In de, this message translates to:
  /// **'Vorheriger'**
  String get previous;

  /// No description provided for @next.
  ///
  /// In de, this message translates to:
  /// **'Nächster'**
  String get next;

  /// No description provided for @matchHitOf.
  ///
  /// In de, this message translates to:
  /// **'Treffer {n} von {total}'**
  String matchHitOf(int n, int total);

  /// No description provided for @matchApplyFields.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Feld übernehmen} other{{count} Felder übernehmen}}'**
  String matchApplyFields(int count);

  /// No description provided for @matchScore.
  ///
  /// In de, this message translates to:
  /// **'passt zu {score} Prozent'**
  String matchScore(int score);

  /// No description provided for @matchBest.
  ///
  /// In de, this message translates to:
  /// **'Bester Treffer'**
  String get matchBest;

  /// No description provided for @matchFillsEmpty.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{füllt 1 leeres Feld} other{füllt {count} leere Felder}}'**
  String matchFillsEmpty(int count);

  /// No description provided for @matchCompare.
  ///
  /// In de, this message translates to:
  /// **'Vergleichen'**
  String get matchCompare;

  /// No description provided for @matchEditions.
  ///
  /// In de, this message translates to:
  /// **'{count} Ausgaben zusammengefasst'**
  String matchEditions(int count);

  /// No description provided for @fieldMissing.
  ///
  /// In de, this message translates to:
  /// **'fehlt'**
  String get fieldMissing;

  /// No description provided for @matchSame.
  ///
  /// In de, this message translates to:
  /// **'gleich'**
  String get matchSame;

  /// No description provided for @matchNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt'**
  String get matchNow;

  /// No description provided for @matchNewCover.
  ///
  /// In de, this message translates to:
  /// **'Neues Cover'**
  String get matchNewCover;

  /// No description provided for @matchLocked.
  ///
  /// In de, this message translates to:
  /// **'gesperrt'**
  String get matchLocked;

  /// No description provided for @navMetadata.
  ///
  /// In de, this message translates to:
  /// **'Metadaten'**
  String get navMetadata;

  /// No description provided for @metadataEditorHint.
  ///
  /// In de, this message translates to:
  /// **'Angaben vieler Bücher prüfen und bearbeiten: suchen, filtern, anhaken, gemeinsam ändern'**
  String get metadataEditorHint;

  /// No description provided for @metadataAllLibraries.
  ///
  /// In de, this message translates to:
  /// **'Alle Bibliotheken'**
  String get metadataAllLibraries;

  /// No description provided for @metadataMissing.
  ///
  /// In de, this message translates to:
  /// **'Fehlt: {field}'**
  String metadataMissing(String field);

  /// No description provided for @metadataOnlySelection.
  ///
  /// In de, this message translates to:
  /// **'{count} aus der Bibliothek'**
  String metadataOnlySelection(int count);

  /// No description provided for @metadataCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Buch} other{{count} Bücher}}'**
  String metadataCount(int count);

  /// No description provided for @metadataCountMore.
  ///
  /// In de, this message translates to:
  /// **'{count} Bücher geladen, weitere vorhanden'**
  String metadataCountMore(int count);

  /// No description provided for @selectedCount.
  ///
  /// In de, this message translates to:
  /// **'{count} ausgewählt'**
  String selectedCount(int count);

  /// No description provided for @selectAllResults.
  ///
  /// In de, this message translates to:
  /// **'Alle Treffer auswählen'**
  String get selectAllResults;

  /// No description provided for @selectAll.
  ///
  /// In de, this message translates to:
  /// **'Alle auswählen'**
  String get selectAll;

  /// No description provided for @clearSelection.
  ///
  /// In de, this message translates to:
  /// **'Auswahl aufheben'**
  String get clearSelection;

  /// No description provided for @select.
  ///
  /// In de, this message translates to:
  /// **'Auswählen'**
  String get select;

  /// No description provided for @openInMetadata.
  ///
  /// In de, this message translates to:
  /// **'In Metadaten öffnen'**
  String get openInMetadata;

  /// No description provided for @seriesIndexShort.
  ///
  /// In de, this message translates to:
  /// **'Nr.'**
  String get seriesIndexShort;

  /// No description provided for @metadataBookOf.
  ///
  /// In de, this message translates to:
  /// **'Buch {n} von {total}'**
  String metadataBookOf(int n, int total);

  /// No description provided for @metadataDetails.
  ///
  /// In de, this message translates to:
  /// **'Angaben'**
  String get metadataDetails;

  /// No description provided for @matchTab.
  ///
  /// In de, this message translates to:
  /// **'Abgleich'**
  String get matchTab;

  /// No description provided for @bulkTitle.
  ///
  /// In de, this message translates to:
  /// **'{count} Bücher bearbeiten'**
  String bulkTitle(int count);

  /// No description provided for @bulkHint.
  ///
  /// In de, this message translates to:
  /// **'Geändert wird nur, was du in einem Feld änderst – bei allen ausgewählten Büchern.'**
  String get bulkHint;

  /// No description provided for @bulkFields.
  ///
  /// In de, this message translates to:
  /// **'Felder'**
  String get bulkFields;

  /// No description provided for @replaceTab.
  ///
  /// In de, this message translates to:
  /// **'Suchen und ersetzen'**
  String get replaceTab;

  /// No description provided for @numbersSequential.
  ///
  /// In de, this message translates to:
  /// **'Fortlaufend'**
  String get numbersSequential;

  /// No description provided for @numbersFrom.
  ///
  /// In de, this message translates to:
  /// **'ab'**
  String get numbersFrom;

  /// No description provided for @numbersClear.
  ///
  /// In de, this message translates to:
  /// **'Nummer entfernen'**
  String get numbersClear;

  /// No description provided for @numbersOrderHint.
  ///
  /// In de, this message translates to:
  /// **'in der Reihenfolge der Tabelle'**
  String get numbersOrderHint;

  /// No description provided for @tagsAdd.
  ///
  /// In de, this message translates to:
  /// **'Hinzufügen'**
  String get tagsAdd;

  /// No description provided for @tagsRemove.
  ///
  /// In de, this message translates to:
  /// **'Entfernen'**
  String get tagsRemove;

  /// No description provided for @tagsReplace.
  ///
  /// In de, this message translates to:
  /// **'Ersetzen'**
  String get tagsReplace;

  /// No description provided for @tagsReplaceFrom.
  ///
  /// In de, this message translates to:
  /// **'Diese Genres …'**
  String get tagsReplaceFrom;

  /// No description provided for @tagsReplaceTo.
  ///
  /// In de, this message translates to:
  /// **'… ersetzen durch'**
  String get tagsReplaceTo;

  /// No description provided for @bulkLockHint.
  ///
  /// In de, this message translates to:
  /// **'Was du hier änderst, wird gesperrt: Scan und Abgleich lassen es stehen.'**
  String get bulkLockHint;

  /// No description provided for @preview.
  ///
  /// In de, this message translates to:
  /// **'Vorschau'**
  String get preview;

  /// No description provided for @previewTitle.
  ///
  /// In de, this message translates to:
  /// **'Änderungen prüfen'**
  String get previewTitle;

  /// No description provided for @previewNothing.
  ///
  /// In de, this message translates to:
  /// **'Nichts zu ändern: die Bücher haben diese Angaben schon.'**
  String get previewNothing;

  /// No description provided for @previewSummary.
  ///
  /// In de, this message translates to:
  /// **'{changed, plural, =1{1 Buch wird geändert} other{{changed} Bücher werden geändert}}, {same} bleiben gleich.'**
  String previewSummary(int changed, int same);

  /// No description provided for @previewApply.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Buch ändern} other{{count} Bücher ändern}}'**
  String previewApply(int count);

  /// No description provided for @saving.
  ///
  /// In de, this message translates to:
  /// **'Speichere {n} von {total} …'**
  String saving(int n, int total);

  /// No description provided for @savedBooks.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Buch gespeichert} other{{count} Bücher gespeichert}}'**
  String savedBooks(int count);

  /// No description provided for @replaceField.
  ///
  /// In de, this message translates to:
  /// **'Feld'**
  String get replaceField;

  /// No description provided for @replaceFind.
  ///
  /// In de, this message translates to:
  /// **'Suchen nach'**
  String get replaceFind;

  /// No description provided for @replaceWith.
  ///
  /// In de, this message translates to:
  /// **'Ersetzen durch'**
  String get replaceWith;

  /// No description provided for @replaceWhole.
  ///
  /// In de, this message translates to:
  /// **'Ganzer Eintrag muss passen'**
  String get replaceWhole;

  /// No description provided for @replaceCase.
  ///
  /// In de, this message translates to:
  /// **'Groß- und Kleinschreibung beachten'**
  String get replaceCase;

  /// No description provided for @replaceNoMatch.
  ///
  /// In de, this message translates to:
  /// **'Trifft auf keines der ausgewählten Bücher zu.'**
  String get replaceNoMatch;

  /// No description provided for @replaceMatches.
  ///
  /// In de, this message translates to:
  /// **'Trifft {count} von {total} Büchern, z. B. „{example}“'**
  String replaceMatches(int count, int total, String example);

  /// No description provided for @bulkMatchHint.
  ///
  /// In de, this message translates to:
  /// **'Pro Buch wird der beste Treffer aller Quellen gesucht. Ab {score} % ist er vorausgewählt; unsichere prüfst du selbst.'**
  String bulkMatchHint(int score);

  /// No description provided for @bulkMatchLimit.
  ///
  /// In de, this message translates to:
  /// **'Online-Abgleich für die ersten {max} von {total} Büchern.'**
  String bulkMatchLimit(int max, int total);

  /// No description provided for @bulkMatchOnlyEmpty.
  ///
  /// In de, this message translates to:
  /// **'Nur leere Felder füllen'**
  String get bulkMatchOnlyEmpty;

  /// No description provided for @bulkMatchReplaceCover.
  ///
  /// In de, this message translates to:
  /// **'Vorhandene Cover ersetzen'**
  String get bulkMatchReplaceCover;

  /// No description provided for @bulkMatchStart.
  ///
  /// In de, this message translates to:
  /// **'{count} Bücher online abgleichen'**
  String bulkMatchStart(int count);

  /// No description provided for @bulkMatchRunning.
  ///
  /// In de, this message translates to:
  /// **'{n} von {total} gesucht'**
  String bulkMatchRunning(int n, int total);

  /// No description provided for @bulkMatchApply.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Buch aktualisieren} other{{count} Bücher aktualisieren}}'**
  String bulkMatchApply(int count);

  /// No description provided for @bulkMatchFills.
  ///
  /// In de, this message translates to:
  /// **'füllt: {fields}'**
  String bulkMatchFills(String fields);

  /// No description provided for @matchCheck.
  ///
  /// In de, this message translates to:
  /// **'Prüfen'**
  String get matchCheck;

  /// No description provided for @matchSearch.
  ///
  /// In de, this message translates to:
  /// **'Suchen'**
  String get matchSearch;

  /// No description provided for @coverPresent.
  ///
  /// In de, this message translates to:
  /// **'vorhanden'**
  String get coverPresent;

  /// No description provided for @unsavedFields.
  ///
  /// In de, this message translates to:
  /// **'An „{title}“ {count, plural, =1{ist 1 Feld} other{sind {count} Felder}} geändert. Speichern oder verwerfen?'**
  String unsavedFields(String title, int count);

  /// No description provided for @fieldsChanged.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Feld geändert} other{{count} Felder geändert}}'**
  String fieldsChanged(int count);

  /// No description provided for @matchSourceFailed.
  ///
  /// In de, this message translates to:
  /// **'{name} · nicht erreichbar'**
  String matchSourceFailed(String name);

  /// No description provided for @coverEnlarge.
  ///
  /// In de, this message translates to:
  /// **'Vergrößern'**
  String get coverEnlarge;

  /// No description provided for @settingsWriteFiles.
  ///
  /// In de, this message translates to:
  /// **'In Dateien schreiben'**
  String get settingsWriteFiles;

  /// No description provided for @settingsWriteFilesHint.
  ///
  /// In de, this message translates to:
  /// **'Jede Änderung auch direkt in die Buchdatei schreiben: beim Speichern, bei Sammeländerungen, im Abgleich, bei der Übernahme aus dem Eingang und beim Umbenennen oder Entfernen von Autoren, Reihen und Genres. Geschrieben wird in EPUB (auch ein eigenes Cover und die ISBN), CBZ (als ComicInfo.xml), PDF (Titel, Autoren, Beschreibung, Genres) und Hörbücher. Dann bleiben die Angaben erhalten, auch wenn die Bibliothek neu eingelesen wird. CBR, CB7, MOBI, AZW3 und FB2 lassen sich nicht beschreiben; ihre Angaben kommen auf Wunsch in eine Datei daneben. Ausgeschaltet bleibt die Datei unverändert, bis du „In Datei schreiben“ wählst.'**
  String get settingsWriteFilesHint;

  /// No description provided for @settingWriteOnSave.
  ///
  /// In de, this message translates to:
  /// **'Beim Speichern auch in die Datei schreiben'**
  String get settingWriteOnSave;

  /// No description provided for @err_saved_not_written.
  ///
  /// In de, this message translates to:
  /// **'Gespeichert, aber nicht in die Datei geschrieben.'**
  String get err_saved_not_written;

  /// No description provided for @publisher.
  ///
  /// In de, this message translates to:
  /// **'Verlag'**
  String get publisher;

  /// No description provided for @tagPresent.
  ///
  /// In de, this message translates to:
  /// **'Schon vorhanden'**
  String get tagPresent;

  /// No description provided for @tagRestore.
  ///
  /// In de, this message translates to:
  /// **'„{tag}“ wieder aufnehmen'**
  String tagRestore(String tag);

  /// No description provided for @tagRemove.
  ///
  /// In de, this message translates to:
  /// **'„{tag}“ nicht übernehmen'**
  String tagRemove(String tag);

  /// No description provided for @removeNameConfirm.
  ///
  /// In de, this message translates to:
  /// **'„{name}“ von allen Büchern entfernen? Betroffen: {books}.\n\nDie Bücher selbst bleiben. Der Server merkt sich das, damit es beim nächsten Scan nicht aus den Dateien zurückkommt. Ist „Beim Speichern auch in die Datei schreiben“ eingeschaltet, werden auch die Dateien angepasst.'**
  String removeNameConfirm(String name, String books);

  /// No description provided for @nameRemoved.
  ///
  /// In de, this message translates to:
  /// **'Entfernt'**
  String get nameRemoved;

  /// No description provided for @canChangePassword.
  ///
  /// In de, this message translates to:
  /// **'Darf sein Passwort ändern'**
  String get canChangePassword;

  /// No description provided for @canChangePasswordHint.
  ///
  /// In de, this message translates to:
  /// **'Aus z. B. für ein gemeinsames Demo-Konto'**
  String get canChangePasswordHint;

  /// No description provided for @passwordFixed.
  ///
  /// In de, this message translates to:
  /// **'Passwort fest'**
  String get passwordFixed;

  /// No description provided for @err_password_change_disabled.
  ///
  /// In de, this message translates to:
  /// **'Für dieses Konto ist das Ändern des Passworts gesperrt.'**
  String get err_password_change_disabled;

  /// No description provided for @matchSeries.
  ///
  /// In de, this message translates to:
  /// **'{name} · Band {number}'**
  String matchSeries(String name, String number);

  /// No description provided for @matchIssues.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Heft} other{{count} Hefte}}'**
  String matchIssues(int count);

  /// No description provided for @autoMatch.
  ///
  /// In de, this message translates to:
  /// **'Automatischer Abgleich'**
  String get autoMatch;

  /// No description provided for @autoMatchHint.
  ///
  /// In de, this message translates to:
  /// **'Sucht Metadaten online und übernimmt nur sichere Treffer. Alles andere landet in „Abgleich prüfen“.'**
  String get autoMatchHint;

  /// No description provided for @autoMatchFor.
  ///
  /// In de, this message translates to:
  /// **'Automatischer Abgleich für diese Bibliothek'**
  String get autoMatchFor;

  /// No description provided for @autoMatchWhen.
  ///
  /// In de, this message translates to:
  /// **'Wann'**
  String get autoMatchWhen;

  /// No description provided for @autoMatchOnScan.
  ///
  /// In de, this message translates to:
  /// **'Neue Bücher gleich nach dem Einlesen'**
  String get autoMatchOnScan;

  /// No description provided for @autoMatchNightly.
  ///
  /// In de, this message translates to:
  /// **'Nachts Bücher mit Lücken nachholen'**
  String get autoMatchNightly;

  /// No description provided for @autoMatchNightlyLimit.
  ///
  /// In de, this message translates to:
  /// **'Höchstens pro Nacht'**
  String get autoMatchNightlyLimit;

  /// No description provided for @autoMatchRunNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt für diese Bibliothek starten'**
  String get autoMatchRunNow;

  /// No description provided for @autoMatchStatus.
  ///
  /// In de, this message translates to:
  /// **'{unmatched} Bücher noch nie abgeglichen · {queued} warten'**
  String autoMatchStatus(int unmatched, int queued);

  /// No description provided for @autoMatchQueued.
  ///
  /// In de, this message translates to:
  /// **'{count} Bücher eingereiht'**
  String autoMatchQueued(int count);

  /// No description provided for @autoMatchWhat.
  ///
  /// In de, this message translates to:
  /// **'Was übernommen wird'**
  String get autoMatchWhat;

  /// No description provided for @autoMatchOnlyEmpty.
  ///
  /// In de, this message translates to:
  /// **'Nur leere Felder füllen'**
  String get autoMatchOnlyEmpty;

  /// No description provided for @autoMatchOverwrite.
  ///
  /// In de, this message translates to:
  /// **'Auch vorhandene überschreiben'**
  String get autoMatchOverwrite;

  /// No description provided for @autoMatchNever.
  ///
  /// In de, this message translates to:
  /// **'Gesperrte Felder bleiben immer unberührt. Autoren ändert der Abgleich nie, den Titel nur, wenn er angehakt ist; ein Titel aus dem Dateinamen gilt als leer. Genres kommen hinzu, vorhandene bleiben. Seitenzahl und Dauer füllt er nur, wo die Datei selbst keine liefert.'**
  String get autoMatchNever;

  /// No description provided for @autoMatchFile.
  ///
  /// In de, this message translates to:
  /// **'In die Datei geschrieben wird nur, wenn „Beim Speichern auch in die Datei schreiben“ an ist.'**
  String get autoMatchFile;

  /// No description provided for @autoMatchSources.
  ///
  /// In de, this message translates to:
  /// **'Quellen in dieser Reihenfolge'**
  String get autoMatchSources;

  /// No description provided for @autoMatchSourcesHint.
  ///
  /// In de, this message translates to:
  /// **'Gewählt ist, was zur Bibliothek passt; ziehen zum Umsortieren.'**
  String get autoMatchSourcesHint;

  /// No description provided for @autoMatchSafe.
  ///
  /// In de, this message translates to:
  /// **'Wann ein Treffer als sicher gilt'**
  String get autoMatchSafe;

  /// No description provided for @autoMatchSafeHint.
  ///
  /// In de, this message translates to:
  /// **'Gilt nur für diese Bibliothek.'**
  String get autoMatchSafeHint;

  /// No description provided for @autoMatchIsbn.
  ///
  /// In de, this message translates to:
  /// **'Gleiche ISBN'**
  String get autoMatchIsbn;

  /// No description provided for @autoMatchIsbnHint.
  ///
  /// In de, this message translates to:
  /// **'gilt immer als sicher'**
  String get autoMatchIsbnHint;

  /// No description provided for @autoMatchMinScore.
  ///
  /// In de, this message translates to:
  /// **'Mindestens „passt zu“'**
  String get autoMatchMinScore;

  /// No description provided for @autoMatchMinScoreHint.
  ///
  /// In de, this message translates to:
  /// **'Titel, Autor und Jahr zusammen'**
  String get autoMatchMinScoreHint;

  /// No description provided for @autoMatchLead.
  ///
  /// In de, this message translates to:
  /// **'Vorsprung vor dem zweitbesten Treffer'**
  String get autoMatchLead;

  /// No description provided for @autoMatchLeadHint.
  ///
  /// In de, this message translates to:
  /// **'Liegen zwei Bücher fast gleichauf, ist unklar, welches gemeint ist. Andere Ausgaben desselben Buchs zählen nicht.'**
  String get autoMatchLeadHint;

  /// No description provided for @autoMatchLeadValue.
  ///
  /// In de, this message translates to:
  /// **'{n} Prozentpunkte'**
  String autoMatchLeadValue(int n);

  /// No description provided for @autoMatchBonus.
  ///
  /// In de, this message translates to:
  /// **'Nummer vor dem Titel passt zum Band'**
  String get autoMatchBonus;

  /// No description provided for @autoMatchBonusHint.
  ///
  /// In de, this message translates to:
  /// **'„005 - …“ und Band 5 der Quelle: 5 Punkte mehr, der Titel bleibt'**
  String get autoMatchBonusHint;

  /// No description provided for @autoMatchComic.
  ///
  /// In de, this message translates to:
  /// **'Comics: Reihe und Heftnummer müssen passen'**
  String get autoMatchComic;

  /// No description provided for @scoreInfo.
  ///
  /// In de, this message translates to:
  /// **'So wird „passt zu“ gezählt'**
  String get scoreInfo;

  /// No description provided for @scoreInfoIntro.
  ///
  /// In de, this message translates to:
  /// **'Jeder Treffer wird mit deinem Buch verglichen. Die Punkte ergeben die Prozentzahl, höchstens 100.'**
  String get scoreInfoIntro;

  /// No description provided for @scoreTitleSame.
  ///
  /// In de, this message translates to:
  /// **'Titel genau gleich'**
  String get scoreTitleSame;

  /// No description provided for @scoreTitleStart.
  ///
  /// In de, this message translates to:
  /// **'Titel fängt gleich an (z. B. mit Untertitel)'**
  String get scoreTitleStart;

  /// No description provided for @scoreTitlePart.
  ///
  /// In de, this message translates to:
  /// **'Titel nur teilweise gleich'**
  String get scoreTitlePart;

  /// No description provided for @scoreTitlePartValue.
  ///
  /// In de, this message translates to:
  /// **'anteilig bis 50'**
  String get scoreTitlePartValue;

  /// No description provided for @scoreAuthor.
  ///
  /// In de, this message translates to:
  /// **'Autor passt (Nachname)'**
  String get scoreAuthor;

  /// No description provided for @scoreComic.
  ///
  /// In de, this message translates to:
  /// **'Comics: Reihe und Heft passen (statt Autor)'**
  String get scoreComic;

  /// No description provided for @scoreYear.
  ///
  /// In de, this message translates to:
  /// **'Erscheinungsjahr passt'**
  String get scoreYear;

  /// No description provided for @scoreBand.
  ///
  /// In de, this message translates to:
  /// **'Nummer vor dem Titel = Band der Quelle'**
  String get scoreBand;

  /// No description provided for @scoreIsbn.
  ///
  /// In de, this message translates to:
  /// **'Gleiche ISBN'**
  String get scoreIsbn;

  /// No description provided for @scoreIsbnValue.
  ///
  /// In de, this message translates to:
  /// **'90 bis 100'**
  String get scoreIsbnValue;

  /// No description provided for @scoreNumberNote.
  ///
  /// In de, this message translates to:
  /// **'Die Nummer vor dem Titel („005 - “) zählt beim Titel nicht mit.'**
  String get scoreNumberNote;

  /// No description provided for @scoreExample.
  ///
  /// In de, this message translates to:
  /// **'Beispiel: „005 - Borkumer Inselglitzer“ von Dörte Jensen gegen „Borkumer Inselglitzer. Ostfrieslandkrimi“, Band 5: Titel fängt gleich an 48 + Autor 30 + Band 5 = 83 %.'**
  String get scoreExample;

  /// No description provided for @scoreLeadNote.
  ///
  /// In de, this message translates to:
  /// **'Vorsprung: Hat der beste Treffer 82 % und ein anderes Buch 78 %, sind beide fast gleich gut. Dann landet das Buch in „Abgleich prüfen“, auch über der Mindestgrenze.'**
  String get scoreLeadNote;

  /// No description provided for @reviewMatches.
  ///
  /// In de, this message translates to:
  /// **'Abgleich prüfen'**
  String get reviewMatches;

  /// No description provided for @reviewMatchesHint.
  ///
  /// In de, this message translates to:
  /// **'Treffer, die der automatische Abgleich nicht allein übernommen hat'**
  String get reviewMatchesHint;

  /// No description provided for @reviewTab.
  ///
  /// In de, this message translates to:
  /// **'Prüfen · {n}'**
  String reviewTab(int n);

  /// No description provided for @appliedTab.
  ///
  /// In de, this message translates to:
  /// **'Übernommen · {n}'**
  String appliedTab(int n);

  /// No description provided for @noHitTab.
  ///
  /// In de, this message translates to:
  /// **'Kein Treffer · {n}'**
  String noHitTab(int n);

  /// No description provided for @autoMatchRunning.
  ///
  /// In de, this message translates to:
  /// **'Läuft: {library} · {n} warten'**
  String autoMatchRunning(String library, int n);

  /// No description provided for @acceptAbove.
  ///
  /// In de, this message translates to:
  /// **'Alle ab {n} % übernehmen'**
  String acceptAbove(int n);

  /// No description provided for @acceptAboveConfirm.
  ///
  /// In de, this message translates to:
  /// **'Alle Treffer mit mindestens {n} % übernehmen? Jede Übernahme lässt sich einzeln rückgängig machen.'**
  String acceptAboveConfirm(int n);

  /// No description provided for @acceptedCount.
  ///
  /// In de, this message translates to:
  /// **'{n} übernommen'**
  String acceptedCount(int n);

  /// No description provided for @seriesReadOf.
  ///
  /// In de, this message translates to:
  /// **'{read}/{count}'**
  String seriesReadOf(int read, int count);

  /// No description provided for @clearQueue.
  ///
  /// In de, this message translates to:
  /// **'Leeren'**
  String get clearQueue;

  /// No description provided for @clearQueueConfirm.
  ///
  /// In de, this message translates to:
  /// **'Die wartenden Bücher werden nicht abgeglichen. Bereits geprüfte, übernommene und Bücher ohne Treffer bleiben. Warteschlange leeren?'**
  String get clearQueueConfirm;

  /// No description provided for @takeOver.
  ///
  /// In de, this message translates to:
  /// **'Übernehmen'**
  String get takeOver;

  /// No description provided for @compareHit.
  ///
  /// In de, this message translates to:
  /// **'Vergleichen'**
  String get compareHit;

  /// No description provided for @skipHit.
  ///
  /// In de, this message translates to:
  /// **'Überspringen'**
  String get skipHit;

  /// No description provided for @undoHit.
  ///
  /// In de, this message translates to:
  /// **'Rückgängig'**
  String get undoHit;

  /// No description provided for @undone.
  ///
  /// In de, this message translates to:
  /// **'Rückgängig gemacht'**
  String get undone;

  /// No description provided for @searchMyself.
  ///
  /// In de, this message translates to:
  /// **'Selbst suchen'**
  String get searchMyself;

  /// No description provided for @nothingToReview.
  ///
  /// In de, this message translates to:
  /// **'Nichts zu prüfen.'**
  String get nothingToReview;

  /// No description provided for @reasonIsbn.
  ///
  /// In de, this message translates to:
  /// **'gleiche ISBN'**
  String get reasonIsbn;

  /// No description provided for @reasonScore.
  ///
  /// In de, this message translates to:
  /// **'sicherer Treffer'**
  String get reasonScore;

  /// No description provided for @reasonManual.
  ///
  /// In de, this message translates to:
  /// **'von Hand übernommen'**
  String get reasonManual;

  /// No description provided for @reasonBelowMin.
  ///
  /// In de, this message translates to:
  /// **'unter der Mindestgrenze'**
  String get reasonBelowMin;

  /// No description provided for @reasonClose.
  ///
  /// In de, this message translates to:
  /// **'zwei Bücher fast gleich gut'**
  String get reasonClose;

  /// No description provided for @reasonComic.
  ///
  /// In de, this message translates to:
  /// **'Reihe oder Heft passt nicht'**
  String get reasonComic;

  /// No description provided for @reasonNoHit.
  ///
  /// In de, this message translates to:
  /// **'nichts gefunden'**
  String get reasonNoHit;

  /// No description provided for @statusReview.
  ///
  /// In de, this message translates to:
  /// **'{n} zu prüfen'**
  String statusReview(int n);

  /// No description provided for @showControls.
  ///
  /// In de, this message translates to:
  /// **'Sortierung und Filter zeigen'**
  String get showControls;

  /// No description provided for @hideControls.
  ///
  /// In de, this message translates to:
  /// **'Sortierung und Filter ausblenden'**
  String get hideControls;

  /// No description provided for @sortAscending.
  ///
  /// In de, this message translates to:
  /// **'Aufsteigend'**
  String get sortAscending;

  /// No description provided for @sortDescending.
  ///
  /// In de, this message translates to:
  /// **'Absteigend'**
  String get sortDescending;

  /// No description provided for @activeFilters.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Filter} other{{count} Filter}}'**
  String activeFilters(int count);

  /// No description provided for @err_provider_paused.
  ///
  /// In de, this message translates to:
  /// **'Die Quelle pausiert gerade (Abfragelimit erreicht oder gestört). Bitte später noch einmal versuchen.'**
  String get err_provider_paused;

  /// No description provided for @providerPausedUntil.
  ///
  /// In de, this message translates to:
  /// **'{provider} pausiert bis {time} (Limit erreicht oder gestört)'**
  String providerPausedUntil(String provider, String time);

  /// No description provided for @err_comic_unreadable.
  ///
  /// In de, this message translates to:
  /// **'Dieser Comic lässt sich nicht entpacken. Er ist beschädigt, hat ein Passwort oder ist auf eine Art gepackt, die Cartarium nicht lesen kann.'**
  String get err_comic_unreadable;

  /// No description provided for @autoSleep.
  ///
  /// In de, this message translates to:
  /// **'Nachts automatisch einschalten'**
  String get autoSleep;

  /// No description provided for @autoSleepHint.
  ///
  /// In de, this message translates to:
  /// **'Startet beim Hören in diesem Zeitraum von selbst. Schaltest du ihn dabei aus, bleibt er bis zum Ende des Zeitraums aus.'**
  String get autoSleepHint;

  /// No description provided for @autoSleepFrom.
  ///
  /// In de, this message translates to:
  /// **'Von'**
  String get autoSleepFrom;

  /// No description provided for @autoSleepTo.
  ///
  /// In de, this message translates to:
  /// **'Bis'**
  String get autoSleepTo;

  /// No description provided for @bookFolders.
  ///
  /// In de, this message translates to:
  /// **'Bücherordner'**
  String get bookFolders;

  /// No description provided for @navAudiodramas.
  ///
  /// In de, this message translates to:
  /// **'Hörspiele'**
  String get navAudiodramas;

  /// No description provided for @hideAudiodramas.
  ///
  /// In de, this message translates to:
  /// **'Hörspiele ausblenden'**
  String get hideAudiodramas;

  /// No description provided for @customizeMenuHint.
  ///
  /// In de, this message translates to:
  /// **'Ziehen ändert die Reihenfolge, der Schalter blendet einen Punkt aus dem Menü aus.'**
  String get customizeMenuHint;

  /// No description provided for @showInMenu.
  ///
  /// In de, this message translates to:
  /// **'{name} im Menü zeigen'**
  String showInMenu(String name);

  /// No description provided for @audioUnitQuestion.
  ///
  /// In de, this message translates to:
  /// **'Was ist ein Titel?'**
  String get audioUnitQuestion;

  /// No description provided for @audioUnitFolder.
  ///
  /// In de, this message translates to:
  /// **'Jeder Ordner'**
  String get audioUnitFolder;

  /// No description provided for @audioUnitFile.
  ///
  /// In de, this message translates to:
  /// **'Jede Datei'**
  String get audioUnitFile;

  /// No description provided for @audioUnitFolderHint.
  ///
  /// In de, this message translates to:
  /// **'Alle Dateien eines Ordners gehören zusammen, z. B. Kapitel oder CDs.'**
  String get audioUnitFolderHint;

  /// No description provided for @audioUnitFileHint.
  ///
  /// In de, this message translates to:
  /// **'Jede Datei ist ein eigener Titel, auch wenn viele in einem Ordner liegen.'**
  String get audioUnitFileHint;

  /// No description provided for @audioUnitChangeConfirm.
  ///
  /// In de, this message translates to:
  /// **'Die Bibliothek wird neu eingelesen und anders aufgeteilt. Der Hörstand bleibt dabei nur für einen Teil der Titel erhalten.'**
  String get audioUnitChangeConfirm;

  /// No description provided for @audioUnitChangeAction.
  ///
  /// In de, this message translates to:
  /// **'Umstellen'**
  String get audioUnitChangeAction;

  /// No description provided for @err_library_scanning.
  ///
  /// In de, this message translates to:
  /// **'Die Bibliothek wird gerade eingelesen. Bitte danach noch einmal versuchen.'**
  String get err_library_scanning;

  /// No description provided for @imprintTitle.
  ///
  /// In de, this message translates to:
  /// **'Impressum'**
  String get imprintTitle;

  /// No description provided for @imprintBasis.
  ///
  /// In de, this message translates to:
  /// **'Angaben gemäß § 5 DDG'**
  String get imprintBasis;

  /// No description provided for @imprintBody.
  ///
  /// In de, this message translates to:
  /// **'**Anbieter**\nPeter Schäfer\nMartin-Luther-Straße 6\n72108 Rottenburg am Neckar\nDeutschland\n\n**Kontakt**\nTelefon: 0171 1406028\nE-Mail: info@retropeter.de\n\n**Verantwortlich für den Inhalt**\nPeter Schäfer, Anschrift wie oben\n\n**Hinweis**\nCartarium ist ein Open-Source-Projekt (AGPL v3 oder neuer). Der Name und das Logo sind nicht von der Lizenz abgedeckt.'**
  String get imprintBody;

  /// No description provided for @privacyScope.
  ///
  /// In de, this message translates to:
  /// **'für die Apps von Cartarium und www.cartarium.de · Stand: Dezember 2026'**
  String get privacyScope;

  /// No description provided for @privacyWebsite.
  ///
  /// In de, this message translates to:
  /// **'Vollständiger Text mit den Angaben zur Website'**
  String get privacyWebsite;

  /// No description provided for @privacyShortTitle.
  ///
  /// In de, this message translates to:
  /// **'Kurz gesagt'**
  String get privacyShortTitle;

  /// No description provided for @privacyShortBody.
  ///
  /// In de, this message translates to:
  /// **'Cartarium erstellt keine Nutzerprofile und trackt dich nicht. Die App spricht nur mit dem Cartarium Server, den du selbst angibst. Es gibt kein Konto bei uns, keine Werbung und keine Analyse.'**
  String get privacyShortBody;

  /// No description provided for @privacyControllerTitle.
  ///
  /// In de, this message translates to:
  /// **'Verantwortlich'**
  String get privacyControllerTitle;

  /// No description provided for @privacyControllerBody.
  ///
  /// In de, this message translates to:
  /// **'Peter Schäfer\nMartin-Luther-Straße 6\n72108 Rottenburg am Neckar\nDeutschland\nTelefon: 0171 1406028\nE-Mail: info@retropeter.de\nWeitere Angaben im Impressum.'**
  String get privacyControllerBody;

  /// No description provided for @privacyAppsTitle.
  ///
  /// In de, this message translates to:
  /// **'Die Apps (Android und iOS)'**
  String get privacyAppsTitle;

  /// No description provided for @privacyAppsBody.
  ///
  /// In de, this message translates to:
  /// **'Die Apps sind Clients für selbst gehostete Cartarium Server. Sie übertragen keine Daten an uns.\n\n**Verbindung nur zu deinem Server.** Die Apps verbinden sich ausschließlich mit der Server-Adresse, die du eingibst. Für die Verarbeitung dort (Konten, Bücher, Lesestände, Notizen) ist der Betreiber dieses Servers verantwortlich – in der Regel du selbst. Unverschlüsseltes http akzeptieren die Apps nur für Adressen im lokalen Netz und im VPN; überall sonst verlangen sie https. Meldest du dich per OIDC an, öffnet die App dafür die Seite des Anbieters, den der Betreiber eingestellt hat.\n\n**Auf deinem Gerät gespeichert.** Server-Adresse, deine Anmeldung, dein Benutzername, deine Einstellungen, zuletzt geöffnete Bücher im Zwischenspeicher und die Bücher, die du bewusst offline speicherst, samt Lesestand. Die Anmeldung besteht aus Zugangsschlüsseln, nicht aus deinem Passwort, und liegt im geschützten Schlüsselspeicher des Systems (Android Keystore bzw. iOS-Schlüsselbund). Bücher und Einstellungen liegen unverschlüsselt im eigenen Bereich der App. Diese Daten verlassen dein Gerät nicht, außer zu deinem Server.\n\n**Dateien, Kamera und Mikrofon.** Die Apps nutzen weder Kamera noch Mikrofon. Auf Dateien und Fotos greifen sie nur zu, wenn du selbst etwas zum Hochladen auswählst; es wird an deinen Server übertragen, nirgendwo sonst hin. Mitteilungen dienen nur der Steuerung der Hörbuch-Wiedergabe.\n\n**Keine Analyse, keine Werbung, keine Absturzberichte** an uns oder Dritte.\n\n**Löschen.** Meldest du dich ab, löscht die App die Anmeldung, den Zwischenspeicher und die offline gespeicherten Bücher. Beim Deinstallieren werden Bücher und Einstellungen gelöscht. Unter iOS bleibt die Anmeldung im Schlüsselbund des Geräts erhalten; melde dich vorher in der App ab, wenn du das nicht möchtest.'**
  String get privacyAppsBody;

  /// No description provided for @privacyServerTitle.
  ///
  /// In de, this message translates to:
  /// **'Server und Weboberfläche'**
  String get privacyServerTitle;

  /// No description provided for @privacyServerBody.
  ///
  /// In de, this message translates to:
  /// **'Die Server-Software wird von dir oder einem anderen Betreiber selbst betrieben. Konten (Benutzername, Anzeigename, Passwort nur als Hash, auf Wunsch eine E-Mail-Adresse), Lesestände, Lesezeiten, Notizen, Bewertungen, Regale und die Merkliste liegen dort unverschlüsselt und sind für den Betreiber lesbar. Bei jeder Anmeldung und jedem Fehlversuch schreibt der Server Benutzername und IP-Adresse in sein Protokoll; die Einträge bleiben so lange, wie Docker das Container-Protokoll aufbewahrt.\n\n**Was der Server nach außen sendet.** Die Metadatensuche und der automatische Abgleich, wenn er eingeschaltet ist, schicken Suchbegriffe wie Titel, Autor oder ISBN an Open Library, Google Books, die Deutsche Nationalbibliothek, Audible, Hardcover oder Comic Vine (die beiden letzten nur mit eigenem Schlüssel) und laden Cover von dort und von archive.org. Jede Quelle lässt sich in den Einstellungen abschalten. Der E-Mail-Versand nutzt den eingestellten Mailserver, die Anmeldung per OIDC den eingestellten Anbieter. Sonst sendet der Server nichts nach außen, auch nicht an uns.\n\n**Weboberfläche.** Sie speichert deine Anmeldung und deine Einstellungen im lokalen Speicher deines Browsers. Sie setzt keine Cookies. Wer einen Server für andere betreibt, muss selbst über die Verarbeitung informieren.'**
  String get privacyServerBody;

  /// No description provided for @privacyStoresTitle.
  ///
  /// In de, this message translates to:
  /// **'App Store und GitHub'**
  String get privacyStoresTitle;

  /// No description provided for @privacyStoresBody.
  ///
  /// In de, this message translates to:
  /// **'Wenn du Cartarium über TestFlight oder den App Store, als APK von GitHub oder als Server-Image aus der GitHub Container Registry lädst, verarbeiten Apple bzw. GitHub dabei Daten nach ihren eigenen Datenschutzbestimmungen. Wir erhalten von dort höchstens zusammengefasste Statistiken, aus denen du nicht erkennbar bist.'**
  String get privacyStoresBody;

  /// No description provided for @privacyRightsTitle.
  ///
  /// In de, this message translates to:
  /// **'Deine Rechte'**
  String get privacyRightsTitle;

  /// No description provided for @privacyRightsBody.
  ///
  /// In de, this message translates to:
  /// **'Du hast das Recht auf Auskunft, Berichtigung, Löschung, Einschränkung der Verarbeitung, Datenübertragbarkeit und Widerspruch (Art. 15–21 DSGVO). Wende dich dafür an die oben genannte Adresse. Außerdem kannst du dich bei einer Datenschutz-Aufsichtsbehörde beschweren, zum Beispiel beim Landesbeauftragten für den Datenschutz und die Informationsfreiheit Baden-Württemberg.'**
  String get privacyRightsBody;

  /// No description provided for @err_http_not_local.
  ///
  /// In de, this message translates to:
  /// **'Unverschlüsselt (http) verbindet die App nur ins eigene Netz. Für diese Adresse bitte https verwenden.'**
  String get err_http_not_local;

  /// No description provided for @err_invalid_server_url.
  ///
  /// In de, this message translates to:
  /// **'Das ist keine gültige Server-Adresse.'**
  String get err_invalid_server_url;

  /// No description provided for @err_certificate.
  ///
  /// In de, this message translates to:
  /// **'Das Zertifikat des Servers ist ungültig. Die App verbindet deshalb nicht.'**
  String get err_certificate;

  /// No description provided for @err_wrong_server.
  ///
  /// In de, this message translates to:
  /// **'Dies ist kein Cartarium Server.'**
  String get err_wrong_server;

  /// No description provided for @discSummary.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Datei} other{{count} Dateien}} · {size}{duration, select, none{} other{ · {duration}}}'**
  String discSummary(int count, String size, String duration);

  /// No description provided for @titleCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Keine Titel} =1{1 Titel} other{{count} Titel}}'**
  String titleCount(int count);

  /// No description provided for @libraryGroupInfo.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Bibliothek} other{{count} Bibliotheken}}'**
  String libraryGroupInfo(int count);

  /// No description provided for @perFolder.
  ///
  /// In de, this message translates to:
  /// **'pro Ordner'**
  String get perFolder;

  /// No description provided for @perFile.
  ///
  /// In de, this message translates to:
  /// **'pro Datei'**
  String get perFile;

  /// No description provided for @libraryActions.
  ///
  /// In de, this message translates to:
  /// **'Aktionen'**
  String get libraryActions;

  /// No description provided for @libraryKind.
  ///
  /// In de, this message translates to:
  /// **'Art der Bibliothek'**
  String get libraryKind;

  /// No description provided for @libraryKindEbookHint.
  ///
  /// In de, this message translates to:
  /// **'Erscheint unter „Bibliothek“. Audiodateien werden übergangen, CBZ, CBR und CB7 stehen unter „Comics“.'**
  String get libraryKindEbookHint;

  /// No description provided for @libraryKindComicHint.
  ///
  /// In de, this message translates to:
  /// **'Erscheint unter „Comics“, auch PDF und EPUB. Audiodateien werden übergangen.'**
  String get libraryKindComicHint;

  /// No description provided for @libraryKindAudioHint.
  ///
  /// In de, this message translates to:
  /// **'Nur Audiodateien; E-Books, Comics und PDFs werden übergangen.'**
  String get libraryKindAudioHint;

  /// No description provided for @libraryKindChangeConfirm.
  ///
  /// In de, this message translates to:
  /// **'Die Bibliothek wird als „{kind}“ neu eingelesen. Was nicht dazu passt, verschwindet samt Lese- und Hörstand aus Cartarium. Die Dateien selbst bleiben unangetastet.'**
  String libraryKindChangeConfirm(String kind);

  /// No description provided for @libraryKindMissing.
  ///
  /// In de, this message translates to:
  /// **'Art noch nicht festgelegt'**
  String get libraryKindMissing;

  /// No description provided for @libraryKindMissingHint.
  ///
  /// In de, this message translates to:
  /// **'Diese Bibliotheken stammen aus einer älteren Version und lesen noch alles ein. Lege für jede fest, was sie ist. Danach nimmt sie nur noch auf, was dazu passt.'**
  String get libraryKindMissingHint;

  /// No description provided for @libraryKindSet.
  ///
  /// In de, this message translates to:
  /// **'Art festlegen'**
  String get libraryKindSet;

  /// No description provided for @libraryKindSettings.
  ///
  /// In de, this message translates to:
  /// **'Art der Bibliothek'**
  String get libraryKindSettings;

  /// No description provided for @err_wrong_library_kind.
  ///
  /// In de, this message translates to:
  /// **'Diese Datei passt nicht zur Art der gewählten Bibliothek.'**
  String get err_wrong_library_kind;

  /// No description provided for @navComics.
  ///
  /// In de, this message translates to:
  /// **'Comics'**
  String get navComics;

  /// No description provided for @navMore.
  ///
  /// In de, this message translates to:
  /// **'Mehr'**
  String get navMore;

  /// No description provided for @libraryKindMissingOne.
  ///
  /// In de, this message translates to:
  /// **'Diese Bibliothek stammt aus einer älteren Version und liest noch alles ein. Sobald du ihre Art festlegst, nimmt sie nur noch auf, was dazu passt.'**
  String get libraryKindMissingOne;

  /// No description provided for @settingsScan.
  ///
  /// In de, this message translates to:
  /// **'Bibliotheksscan'**
  String get settingsScan;

  /// No description provided for @settingsScanHint.
  ///
  /// In de, this message translates to:
  /// **'Wie der Server neue und geänderte Dateien einliest.'**
  String get settingsScanHint;

  /// No description provided for @settingFastScan.
  ///
  /// In de, this message translates to:
  /// **'Schneller Bibliotheksscan'**
  String get settingFastScan;

  /// No description provided for @settingFastScanHint.
  ///
  /// In de, this message translates to:
  /// **'Liest mehrere Bücher gleichzeitig statt eins nach dem anderen.'**
  String get settingFastScanHint;

  /// No description provided for @settingFastScanWarning.
  ///
  /// In de, this message translates to:
  /// **'Braucht deutlich mehr Rechenleistung, Arbeitsspeicher und Festplattenzugriffe. Auf schwächeren NAS-Geräten reagiert der Server während des Scans langsamer. Es wird weiterhin nur eine Bibliothek zur Zeit eingelesen.'**
  String get settingFastScanWarning;

  /// No description provided for @settingWriteSidecar.
  ///
  /// In de, this message translates to:
  /// **'Sonst eine Datei daneben anlegen'**
  String get settingWriteSidecar;

  /// No description provided for @settingWriteSidecarHint.
  ///
  /// In de, this message translates to:
  /// **'Für Formate, die sich nicht beschreiben lassen: MOBI, AZW3, FB2, CBR und CB7. Beispiel: Buch.mobi.opf'**
  String get settingWriteSidecarHint;

  /// No description provided for @settingsConvertComics.
  ///
  /// In de, this message translates to:
  /// **'Comics umwandeln'**
  String get settingsConvertComics;

  /// No description provided for @settingsConvertComicsHint.
  ///
  /// In de, this message translates to:
  /// **'Eine CBZ lässt sich beschreiben und öffnet im Leser sofort, CBR und CB7 nicht. Was sich nicht umwandeln lässt (mit Passwort, beschädigt, Name schon vergeben), bleibt, wie es ist, und steht im Protokoll.'**
  String get settingsConvertComicsHint;

  /// No description provided for @settingConvertComics.
  ///
  /// In de, this message translates to:
  /// **'CBR und CB7 in CBZ umwandeln'**
  String get settingConvertComics;

  /// No description provided for @settingConvertComicsHint.
  ///
  /// In de, this message translates to:
  /// **'Beim Einlesen und bei der Übernahme aus dem Eingang.'**
  String get settingConvertComicsHint;

  /// No description provided for @settingConvertComicsWarning.
  ///
  /// In de, this message translates to:
  /// **'Das Original wird gelöscht, sobald die neue CBZ geprüft ist. Das lässt sich nicht rückgängig machen.'**
  String get settingConvertComicsWarning;

  /// No description provided for @convertComicsConfirm.
  ///
  /// In de, this message translates to:
  /// **'CBR und CB7 in CBZ umwandeln?\n\n{count, plural, =0{In den Bibliotheken liegt zurzeit kein CBR oder CB7.} =1{1 Comic wird beim nächsten Einlesen umgewandelt.} other{{count} Comics werden beim nächsten Einlesen umgewandelt.}} Neue kommen künftig gleich als CBZ an. Die Originale werden gelöscht, sobald die neue Datei geprüft ist. Das lässt sich nicht rückgängig machen.'**
  String convertComicsConfirm(int count);

  /// No description provided for @convertComicsAction.
  ///
  /// In de, this message translates to:
  /// **'Umwandeln'**
  String get convertComicsAction;

  /// No description provided for @auditComicsConverted.
  ///
  /// In de, this message translates to:
  /// **'Comics in CBZ umgewandelt'**
  String get auditComicsConverted;

  /// No description provided for @auditComicsNotConverted.
  ///
  /// In de, this message translates to:
  /// **'Comics nicht umgewandelt'**
  String get auditComicsNotConverted;

  /// No description provided for @taskAutoMatch.
  ///
  /// In de, this message translates to:
  /// **'Metadatenabgleich: {count, plural, =1{noch 1 Buch} other{noch {count} Bücher}}'**
  String taskAutoMatch(int count);

  /// No description provided for @taskAutoMatchIn.
  ///
  /// In de, this message translates to:
  /// **'Metadatenabgleich: {library}, {count, plural, =1{noch 1 Buch} other{noch {count} Bücher}}'**
  String taskAutoMatchIn(String library, int count);

  /// No description provided for @taskAutoMatchPaused.
  ///
  /// In de, this message translates to:
  /// **'{provider} pausiert bis {time}'**
  String taskAutoMatchPaused(String provider, String time);

  /// No description provided for @auditAutoMatchRun.
  ///
  /// In de, this message translates to:
  /// **'Abgleich gestartet'**
  String get auditAutoMatchRun;

  /// No description provided for @auditAutoMatchCleared.
  ///
  /// In de, this message translates to:
  /// **'Warteschlange des Abgleichs geleert'**
  String get auditAutoMatchCleared;

  /// No description provided for @auditAutoMatchSetting.
  ///
  /// In de, this message translates to:
  /// **'Abgleich eingestellt'**
  String get auditAutoMatchSetting;

  /// No description provided for @auditAutoMatchAccept.
  ///
  /// In de, this message translates to:
  /// **'Abgleich übernommen'**
  String get auditAutoMatchAccept;

  /// No description provided for @auditAutoMatchAcceptAll.
  ///
  /// In de, this message translates to:
  /// **'Alle Abgleiche übernommen'**
  String get auditAutoMatchAcceptAll;

  /// No description provided for @auditAutoMatchUndo.
  ///
  /// In de, this message translates to:
  /// **'Abgleich rückgängig gemacht'**
  String get auditAutoMatchUndo;

  /// No description provided for @auditMetadataBulkEdit.
  ///
  /// In de, this message translates to:
  /// **'Mehrere Bücher bearbeitet'**
  String get auditMetadataBulkEdit;

  /// No description provided for @auditWrittenToFile.
  ///
  /// In de, this message translates to:
  /// **'In Datei geschrieben'**
  String get auditWrittenToFile;

  /// No description provided for @auditMissingDeleted.
  ///
  /// In de, this message translates to:
  /// **'Fehlende Bücher gelöscht'**
  String get auditMissingDeleted;

  /// No description provided for @auditNameRemoved.
  ///
  /// In de, this message translates to:
  /// **'Name entfernt'**
  String get auditNameRemoved;

  /// No description provided for @auditLibraryReread.
  ///
  /// In de, this message translates to:
  /// **'Bibliothek neu aus den Dateien eingelesen'**
  String get auditLibraryReread;

  /// No description provided for @auditBookSent.
  ///
  /// In de, this message translates to:
  /// **'An eReader gesendet'**
  String get auditBookSent;

  /// No description provided for @auditEmailTest.
  ///
  /// In de, this message translates to:
  /// **'Test-Mail gesendet'**
  String get auditEmailTest;

  /// No description provided for @matchStepOf.
  ///
  /// In de, this message translates to:
  /// **'{n} von {total}'**
  String matchStepOf(int n, int total);

  /// No description provided for @matchTakeNext.
  ///
  /// In de, this message translates to:
  /// **'{count} übernehmen & weiter'**
  String matchTakeNext(int count);

  /// No description provided for @matchNothingPicked.
  ///
  /// In de, this message translates to:
  /// **'Nichts angehakt'**
  String get matchNothingPicked;

  /// No description provided for @matchDoneNext.
  ///
  /// In de, this message translates to:
  /// **'Erledigt & weiter'**
  String get matchDoneNext;

  /// No description provided for @matchOtherHits.
  ///
  /// In de, this message translates to:
  /// **'Andere Treffer'**
  String get matchOtherHits;

  /// No description provided for @matchShowAll.
  ///
  /// In de, this message translates to:
  /// **'Alle Felder zeigen'**
  String get matchShowAll;

  /// No description provided for @matchShowDiff.
  ///
  /// In de, this message translates to:
  /// **'Nur Unterschiede zeigen'**
  String get matchShowDiff;

  /// No description provided for @subtitle.
  ///
  /// In de, this message translates to:
  /// **'Untertitel'**
  String get subtitle;

  /// No description provided for @edition.
  ///
  /// In de, this message translates to:
  /// **'Auflage'**
  String get edition;

  /// No description provided for @abridgement.
  ///
  /// In de, this message translates to:
  /// **'Fassung'**
  String get abridgement;

  /// No description provided for @abridged.
  ///
  /// In de, this message translates to:
  /// **'Gekürzt'**
  String get abridged;

  /// No description provided for @unabridged.
  ///
  /// In de, this message translates to:
  /// **'Ungekürzt'**
  String get unabridged;

  /// No description provided for @unknown.
  ///
  /// In de, this message translates to:
  /// **'Unbekannt'**
  String get unknown;

  /// No description provided for @credits.
  ///
  /// In de, this message translates to:
  /// **'Weitere Mitwirkende'**
  String get credits;

  /// No description provided for @roleTranslator.
  ///
  /// In de, this message translates to:
  /// **'Übersetzer'**
  String get roleTranslator;

  /// No description provided for @rolePenciller.
  ///
  /// In de, this message translates to:
  /// **'Zeichner'**
  String get rolePenciller;

  /// No description provided for @roleInker.
  ///
  /// In de, this message translates to:
  /// **'Tusche'**
  String get roleInker;

  /// No description provided for @roleColorist.
  ///
  /// In de, this message translates to:
  /// **'Farben'**
  String get roleColorist;

  /// No description provided for @roleLetterer.
  ///
  /// In de, this message translates to:
  /// **'Lettering'**
  String get roleLetterer;

  /// No description provided for @roleCoverArtist.
  ///
  /// In de, this message translates to:
  /// **'Cover-Zeichner'**
  String get roleCoverArtist;

  /// No description provided for @roleEditor.
  ///
  /// In de, this message translates to:
  /// **'Redaktion'**
  String get roleEditor;

  /// No description provided for @storyArc.
  ///
  /// In de, this message translates to:
  /// **'Handlungsbogen'**
  String get storyArc;

  /// No description provided for @storyArcs.
  ///
  /// In de, this message translates to:
  /// **'Handlungsbögen'**
  String get storyArcs;

  /// No description provided for @storyArcPart.
  ///
  /// In de, this message translates to:
  /// **'Teil'**
  String get storyArcPart;

  /// No description provided for @addStoryArc.
  ///
  /// In de, this message translates to:
  /// **'Weiterer Handlungsbogen'**
  String get addStoryArc;

  /// No description provided for @taskReread.
  ///
  /// In de, this message translates to:
  /// **'Bücher neu einlesen: {count, plural, =1{noch 1 Buch} other{noch {count} Bücher}}'**
  String taskReread(int count);

  /// No description provided for @taskRereadHint.
  ///
  /// In de, this message translates to:
  /// **'Einmalig nach dem Update: Cover in voller Größe und neue Angaben aus den Dateien'**
  String get taskRereadHint;

  /// No description provided for @bulkDiffers.
  ///
  /// In de, this message translates to:
  /// **'Verschieden'**
  String get bulkDiffers;

  /// No description provided for @bulkForAll.
  ///
  /// In de, this message translates to:
  /// **'Für alle ändern'**
  String get bulkForAll;

  /// No description provided for @bulkFieldForAll.
  ///
  /// In de, this message translates to:
  /// **'{field} · für alle {count}'**
  String bulkFieldForAll(String field, int count);

  /// No description provided for @bulkClearsAll.
  ///
  /// In de, this message translates to:
  /// **'Leer lassen löscht {field} bei allen {count}'**
  String bulkClearsAll(String field, int count);

  /// No description provided for @bulkSomeLocked.
  ///
  /// In de, this message translates to:
  /// **'Bei {locked} von {count} gesperrt – antippen sperrt bei allen'**
  String bulkSomeLocked(int locked, int count);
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
