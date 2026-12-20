/// The TV page of a menu section, ready for the shell to place.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../app/tv/tv_section.dart';
import '../search/search_logic.dart';
import 'tv_pages.dart';
import 'tv_search_page.dart';
import 'tv_widgets.dart';

/// The page of [section], or null for the sections that are phone screens in a shell branch (Library, Sources,
/// Settings). [searchScope] is where Search opens.
Widget? buildTvPage(TvSection section, {required SearchScope searchScope}) {
  final Widget? page = switch (section) {
    TvSection.home => const TvHomePage(),
    TvSection.search => TvSearchPage(key: ValueKey('search-${searchScope.name}'), initialScope: searchScope),
    TvSection.anime => const TvAnimePage(),
    TvSection.moviesTV => const TvMoviesPage(),
    TvSection.manga => const TvMangaPage(),
    TvSection.library || TvSection.sources || TvSection.settings => null,
  };
  if (page == null) return null;
  return TvPageFrame(child: TvCatalogHost(child: page));
}
