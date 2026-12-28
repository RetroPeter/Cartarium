//! Cover der Quellen laden: nur von erlaubten Rechnern, nur bis zu einer festen Größe –
//! und immer die größte Fassung, die es gibt.

use super::client;
use reqwest::{Client, Url};
use serde_json::Value;

const MAX_COVER_BYTES: usize = 15 * 1024 * 1024;

/// Nur von diesen Rechnern werden Cover geladen. So kann niemand den Server
/// dazu bringen, Adressen im Heimnetz abzurufen.
const COVER_HOSTS: &[&str] = &[
    "covers.openlibrary.org",
    "books.google.com",
    "books.googleusercontent.com",
    "assets.hardcover.app",
    "comicvine.gamespot.com",
    "portal.dnb.de",
    "m.media-amazon.com",
];
/// Open Library leitet Cover an archive.org oder dessen Unterdomains weiter.
const REDIRECT_HOST: &str = "archive.org";

pub(super) fn allowed(url: &Url) -> bool {
    url.scheme() == "https"
        && url.host_str().is_some_and(|h| {
            COVER_HOSTS.contains(&h)
                || h == REDIRECT_HOST
                || h.strip_suffix(REDIRECT_HOST)
                    .is_some_and(|sub| sub.ends_with('.'))
        })
}

async fn fetch(client: &Client, url: Url) -> Result<Vec<u8>, &'static str> {
    if !allowed(&url) {
        return Err("cover_host_not_allowed");
    }
    let mut res = client
        .get(url)
        .send()
        .await
        .map_err(|_| "cover_download_failed")?;
    if !res.status().is_success() {
        return Err("cover_download_failed");
    }
    let mut bytes = Vec::new();
    while let Some(chunk) = res.chunk().await.map_err(|_| "cover_download_failed")? {
        bytes.extend_from_slice(&chunk);
        if bytes.len() > MAX_COVER_BYTES {
            return Err("cover_too_large");
        }
    }
    Ok(bytes)
}

/// Lädt genau diese Adresse (Vorschaubilder in der Trefferliste).
pub async fn download(url: &str) -> Result<Vec<u8>, &'static str> {
    let url = Url::parse(url).map_err(|_| "invalid_cover_url")?;
    fetch(&client().map_err(|_| "cover_download_failed")?, url).await
}

/// Zahl der Pixel, gelesen aus dem Kopf der Datei; `None`, wenn es kein Bild ist.
fn pixels(bytes: &[u8]) -> Option<u64> {
    let (w, h) = image::ImageReader::new(std::io::Cursor::new(bytes))
        .with_guessed_format()
        .ok()?
        .into_dimensions()
        .ok()?;
    // Platzhalter für fehlende Cover sind leere Bilder von 1 × 1
    (w > 1 && h > 1).then(|| u64::from(w) * u64::from(h))
}

/// Amazon (Audible): „…/I/51Tygb1ISyL._SL500_.jpg“ → „…/I/51Tygb1ISyL.jpg“.
/// Ohne die Angabe zwischen den Punkten kommt das Original.
fn amazon_original(url: &Url) -> Option<Url> {
    let name = url.path_segments()?.next_back()?;
    let mut parts = name.split('.');
    let (id, ext) = (parts.next()?, parts.next_back()?);
    // Nur wenn etwas dazwischen steht
    parts.next()?;
    url.join(&format!("{id}.{ext}")).ok()
}

/// Open Library: „/b/id/42-L.jpg“ → erst das Original („42.jpg“), dann die große Fassung.
/// Mit `default=false` meldet der Dienst ein fehlendes Cover, statt ein leeres Bild zu liefern.
fn open_library(url: &Url) -> Vec<Url> {
    let name = url
        .path_segments()
        .and_then(|mut s| s.next_back())
        .unwrap_or_default();
    let Some(id) = ["-S.jpg", "-M.jpg", "-L.jpg"]
        .iter()
        .find_map(|size| name.strip_suffix(size))
    else {
        return Vec::new();
    };
    [format!("{id}.jpg"), format!("{id}-L.jpg")]
        .iter()
        .filter_map(|name| {
            let mut larger = url.join(name).ok()?;
            larger.set_query(Some("default=false"));
            Some(larger)
        })
        .collect()
}

/// Comic Vine: „/a/uploads/scale_medium/6/67663/1-1.jpg“ → „/a/uploads/original/…“
fn comic_vine_original(url: &Url) -> Option<Url> {
    let (size, rest) = url.path().strip_prefix("/a/uploads/")?.split_once('/')?;
    if size == "original" {
        return None;
    }
    let mut original = url.clone();
    original.set_path(&format!("/a/uploads/original/{rest}"));
    Some(original)
}

/// Google: https statt http und ohne das Eselsohr („edge=curl“), das der Dienst in die
/// Ecke zeichnet.
fn google_clean(mut url: Url) -> Url {
    let _ = url.set_scheme("https");
    let kept: Vec<(String, String)> = url
        .query_pairs()
        .filter(|(key, _)| key != "edge")
        .map(|(k, v)| (k.into_owned(), v.into_owned()))
        .collect();
    url.query_pairs_mut().clear().extend_pairs(kept);
    url
}

/// Google nennt die größeren Fassungen nur beim einzelnen Band, nicht in der Suche.
/// Klappt die Abfrage nicht (Limit, Störung), bleibt es beim Vorschaubild.
async fn google_larger(client: &Client, url: &Url, key: Option<&str>) -> Vec<Url> {
    let id = url
        .query_pairs()
        .find(|(k, _)| k == "id")
        .map(|(_, v)| v.into_owned())
        .unwrap_or_default();
    let plain = |b: u8| b.is_ascii_alphanumeric() || b == b'_' || b == b'-';
    if id.is_empty() || !id.bytes().all(plain) {
        return Vec::new();
    }
    let mut request = client
        .get(format!("https://www.googleapis.com/books/v1/volumes/{id}"))
        .query(&[("fields", "volumeInfo/imageLinks")]);
    if let Some(key) = key {
        request = request.query(&[("key", key)]);
    }
    let json: Value = match request.send().await.and_then(|r| r.error_for_status()) {
        Ok(res) => res.json().await.unwrap_or_default(),
        Err(_) => return Vec::new(),
    };
    google_links(&json)
}

fn google_links(volume: &Value) -> Vec<Url> {
    let links = &volume["volumeInfo"]["imageLinks"];
    ["extraLarge", "large", "medium", "small"]
        .iter()
        .filter_map(|size| Url::parse(links[*size].as_str()?).ok())
        .map(google_clean)
        .collect()
}

/// Dasselbe Bild in größeren Fassungen, die größte zuerst; die Adresse selbst steht am Ende.
async fn variants(client: &Client, url: &Url, google_key: Option<&str>) -> Vec<Url> {
    let mut list = match url.host_str() {
        Some("m.media-amazon.com") => amazon_original(url).into_iter().collect(),
        Some("covers.openlibrary.org") => open_library(url),
        Some("comicvine.gamespot.com") => comic_vine_original(url).into_iter().collect(),
        Some("books.google.com") => {
            let mut larger = google_larger(client, url, google_key).await;
            larger.push(google_clean(url.clone()));
            larger
        }
        _ => Vec::new(),
    };
    list.push(url.clone());
    list.dedup();
    list
}

/// Die größte Fassung einer Adresse, die sich laden lässt und ein Bild ist.
async fn largest(
    client: &Client,
    url: &Url,
    google_key: Option<&str>,
) -> Option<(Vec<u8>, u64, Url)> {
    for variant in variants(client, url, google_key).await {
        if let Ok(bytes) = fetch(client, variant.clone()).await
            && let Some(size) = pixels(&bytes)
        {
            return Some((bytes, size, variant));
        }
    }
    None
}

/// Welche Adresse bei einer Auswahl zuletzt gewonnen hat. So lädt das Übernehmen nach der
/// Vorschau nur noch dieses eine Bild. Nur im Speicher, eine Stunde lang.
static CHOSEN: std::sync::Mutex<Vec<(String, Url, i64)>> = std::sync::Mutex::new(Vec::new());
const REMEMBER_SECS: i64 = 3600;
const REMEMBER_MAX: usize = 200;

fn chosen() -> std::sync::MutexGuard<'static, Vec<(String, Url, i64)>> {
    CHOSEN
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

/// Das größte Cover aus den Adressen desselben Buchs bei verschiedenen Quellen; von jeder
/// Quelle wird dafür die größte Fassung geholt, die es gibt.
pub async fn best(urls: &[&str], google_key: Option<&str>) -> Result<Vec<u8>, &'static str> {
    let mut wanted: Vec<Url> = Vec::new();
    for url in urls {
        let url = Url::parse(url).map_err(|_| "invalid_cover_url")?;
        if !allowed(&url) {
            return Err("cover_host_not_allowed");
        }
        if !wanted.contains(&url) {
            wanted.push(url);
        }
    }
    let client = client().map_err(|_| "cover_download_failed")?;
    let mut key: Vec<&str> = wanted.iter().map(Url::as_str).collect();
    key.sort_unstable();
    let key = key.join(" ");
    let now = crate::now();
    let known = chosen()
        .iter()
        .find(|(k, _, at)| *k == key && now - at < REMEMBER_SECS)
        .map(|(_, url, _)| url.clone());
    if let Some(url) = known
        && let Ok(bytes) = fetch(&client, url).await
    {
        return Ok(bytes);
    }
    let found =
        futures_util::future::join_all(wanted.iter().map(|url| largest(&client, url, google_key)))
            .await;
    // Bei gleicher Größe gewinnt die zuerst genannte Quelle
    let mut winner: Option<(Vec<u8>, u64, Url)> = None;
    for candidate in found.into_iter().flatten() {
        if winner.as_ref().is_none_or(|w| candidate.1 > w.1) {
            winner = Some(candidate);
        }
    }
    let (bytes, _, url) = winner.ok_or("cover_download_failed")?;
    let mut list = chosen();
    list.retain(|(k, _, at)| *k != key && now - at < REMEMBER_SECS);
    if list.len() >= REMEMBER_MAX {
        list.remove(0);
    }
    list.push((key, url, now));
    Ok(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn url(s: &str) -> Url {
        Url::parse(s).unwrap()
    }

    #[test]
    fn cover_hosts_are_restricted() {
        let ok = |u: &str| allowed(&url(u));
        assert!(ok("https://covers.openlibrary.org/b/id/1-L.jpg"));
        assert!(ok("https://ia800100.us.archive.org/x.jpg"));
        assert!(ok(
            "https://archive.org/download/olcovers99/olcovers99-L.zip/1-L.jpg"
        ));
        assert!(!ok("http://covers.openlibrary.org/b/id/1-L.jpg"));
        assert!(!ok("https://192.168.1.1/admin"));
        assert!(!ok("https://evilarchive.org/x"));
        assert!(!ok("https://covers.openlibrary.org.evil.com/x"));
    }

    #[test]
    fn larger_variants_per_source() {
        let strings = |list: Vec<Url>| list.iter().map(Url::to_string).collect::<Vec<_>>();
        assert_eq!(
            amazon_original(&url("https://m.media-amazon.com/images/I/51Ty._SL500_.jpg"))
                .unwrap()
                .as_str(),
            "https://m.media-amazon.com/images/I/51Ty.jpg"
        );
        assert_eq!(
            amazon_original(&url(
                "https://m.media-amazon.com/images/I/51Ty._SL500_AA300_PIaudible,BottomRight,13,73_.jpg"
            ))
            .unwrap()
            .as_str(),
            "https://m.media-amazon.com/images/I/51Ty.jpg"
        );
        assert_eq!(
            amazon_original(&url("https://m.media-amazon.com/images/I/51Ty.jpg")),
            None,
            "schon das Original"
        );
        assert_eq!(
            strings(open_library(&url(
                "https://covers.openlibrary.org/b/id/42-L.jpg"
            ))),
            [
                "https://covers.openlibrary.org/b/id/42.jpg?default=false",
                "https://covers.openlibrary.org/b/id/42-L.jpg?default=false"
            ]
        );
        assert!(open_library(&url("https://covers.openlibrary.org/b/id/42.jpg")).is_empty());
        assert_eq!(
            comic_vine_original(&url(
                "https://comicvine.gamespot.com/a/uploads/scale_medium/6/67663/1-1.jpg"
            ))
            .unwrap()
            .as_str(),
            "https://comicvine.gamespot.com/a/uploads/original/6/67663/1-1.jpg"
        );
        assert_eq!(
            comic_vine_original(&url(
                "https://comicvine.gamespot.com/a/uploads/original/6/67663/1-1.jpg"
            )),
            None
        );
    }

    #[test]
    fn google_sizes_come_largest_first_without_the_curl() {
        let volume = serde_json::json!({"volumeInfo": {"imageLinks": {
            "thumbnail": "http://books.google.com/books/content?id=a1&printsec=frontcover&img=1&zoom=1&edge=curl&source=gbs_api",
            "medium": "http://books.google.com/books/content?id=a1&printsec=frontcover&img=1&zoom=3&edge=curl&imgtk=t3&source=gbs_api",
            "extraLarge": "http://books.google.com/books/content?id=a1&printsec=frontcover&img=1&zoom=6&edge=curl&imgtk=t6&source=gbs_api"}}});
        let links: Vec<String> = google_links(&volume).iter().map(Url::to_string).collect();
        assert_eq!(
            links,
            [
                "https://books.google.com/books/content?id=a1&printsec=frontcover&img=1&zoom=6&imgtk=t6&source=gbs_api",
                "https://books.google.com/books/content?id=a1&printsec=frontcover&img=1&zoom=3&imgtk=t3&source=gbs_api"
            ]
        );
        assert!(links.iter().all(|l| allowed(&url(l))));
        assert!(google_links(&serde_json::json!({"error": {"code": 429}})).is_empty());
    }

    #[test]
    fn only_real_images_count() {
        let mut png = Vec::new();
        image::DynamicImage::ImageRgb8(image::RgbImage::new(30, 40))
            .write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png)
            .unwrap();
        assert_eq!(pixels(&png), Some(1200));
        let mut blank = Vec::new();
        image::DynamicImage::ImageRgb8(image::RgbImage::new(1, 1))
            .write_to(
                &mut std::io::Cursor::new(&mut blank),
                image::ImageFormat::Png,
            )
            .unwrap();
        assert_eq!(pixels(&blank), None, "Platzhalter von Open Library");
        assert_eq!(pixels(b"<html>Fehler</html>"), None);
    }

    #[tokio::test]
    async fn best_refuses_foreign_hosts() {
        assert_eq!(
            best(&["https://192.168.1.1/cover.jpg"], None).await,
            Err("cover_host_not_allowed")
        );
        assert_eq!(best(&["kein link"], None).await, Err("invalid_cover_url"));
        assert_eq!(best(&[], None).await, Err("cover_download_failed"));
    }
}
