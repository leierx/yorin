//! An add-on opened as a source (iOS `StremioAddonBrowseView`): a shelf per catalog of its manifest, paging with
//! `skip`, and search within the add-on. Pure rules; the app asks the catalogs.

use crate::addons::AddonRef;
use crate::manifest::Catalog;

/// One catalog shown as a shelf, with the extras that fill it in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Shelf<'a> {
    pub catalog: &'a Catalog,
    /// `(genre, first option)` for a catalog that needs a genre; empty otherwise.
    pub extras: Vec<(String, String)>,
}

impl Shelf<'_> {
    /// `<type>/<catalog id>`: the shelf's id on the page and in the page command.
    pub fn id(&self) -> String {
        self.catalog.key()
    }
}

/// The shelves of an add-on: a catalog with no required extra, or whose only required extra is a genre (the first
/// option fills it); any other required extra (a search-only catalog) has no shelf.
pub fn shelves(addon: &AddonRef) -> Vec<Shelf<'_>> {
    addon
        .manifest
        .catalogs
        .iter()
        .filter_map(|catalog| {
            let required = catalog.required(&[]);
            match required.as_slice() {
                [] => Some(Shelf {
                    catalog,
                    extras: vec![],
                }),
                [genre] if genre.name == "genre" => genre.options.first().map(|first| Shelf {
                    catalog,
                    extras: vec![("genre".into(), first.clone())],
                }),
                _ => None,
            }
        })
        .collect()
}

/// The catalogs that search (a `search` extra and nothing else required).
pub fn search_catalogs(addon: &AddonRef) -> Vec<&Catalog> {
    addon.manifest.catalogs.iter().filter(|c| c.supports_search()).collect()
}

/// The extras for one page of a shelf: its own, then `skip` when later than the first page. `None` when the page
/// can't be asked (a catalog without `skip` has only its first page).
pub fn page_extras(shelf: &Shelf<'_>, skip: u32) -> Option<Vec<(String, String)>> {
    if skip > 0 && !shelf.catalog.pages_with_skip() {
        return None;
    }
    let mut extras = shelf.extras.clone();
    if skip > 0 {
        extras.push(("skip".into(), skip.to_string()));
    }
    Some(extras)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::manifest::Manifest;

    fn addon(catalogs: &str) -> AddonRef {
        let json = format!(
            r#"{{"id":"x","name":"X","version":"1","types":["movie"],"resources":["catalog"],"catalogs":{catalogs}}}"#
        );
        AddonRef::new(
            "https://x.test/manifest.json",
            Manifest::parse_str(&json).expect("manifest"),
            true,
            0,
        )
    }

    const CATALOGS: &str = r#"[
        {"type":"movie","id":"top","name":"Top","extra":[{"name":"skip"},{"name":"search"}]},
        {"type":"movie","id":"genre","name":"By genre","extra":[{"name":"genre","isRequired":true,"options":["Action","Drama"]}]},
        {"type":"movie","id":"needs","name":"Needs","extra":[{"name":"genre","isRequired":true,"options":["A"]},{"name":"year","isRequired":true}]},
        {"type":"series","id":"only-search","name":"Search","extra":[{"name":"search","isRequired":true}]},
        {"type":"series","id":"plain","name":"Plain"}
    ]"#;

    #[test]
    fn shelves_fill_one_required_genre_and_drop_the_rest() {
        let a = addon(CATALOGS);
        let list = shelves(&a);
        let ids: Vec<String> = list.iter().map(Shelf::id).collect();
        assert_eq!(ids, ["movie/top", "movie/genre", "series/plain"]);
        assert_eq!(list[1].extras, [("genre".to_string(), "Action".to_string())]);
        assert!(list[0].extras.is_empty());
    }

    #[test]
    fn search_catalogs_are_those_that_search_with_nothing_else_required() {
        let a = addon(CATALOGS);
        let ids: Vec<String> = search_catalogs(&a).iter().map(|c| c.key()).collect();
        assert_eq!(ids, ["movie/top", "series/only-search"]);
    }

    #[test]
    fn paging_adds_skip_only_where_the_catalog_takes_it() {
        let a = addon(CATALOGS);
        let list = shelves(&a);
        assert_eq!(page_extras(&list[0], 0), Some(vec![]));
        assert_eq!(
            page_extras(&list[0], 40),
            Some(vec![("skip".to_string(), "40".to_string())])
        );
        // No `skip` extra: only the first page exists.
        assert_eq!(page_extras(&list[2], 20), None);
        assert_eq!(page_extras(&list[2], 0), Some(vec![]));
        // A genre shelf keeps its genre on later pages.
        let mut genre = list[1].clone();
        assert_eq!(page_extras(&genre, 20), None);
        genre.extras = vec![("genre".into(), "Drama".into())];
        assert_eq!(page_extras(&genre, 0).unwrap(), genre.extras);
    }
}
