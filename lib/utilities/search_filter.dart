import '../models/audio_model.dart';

class SearchFilter {
  final String? tag;
  final String value;

  const SearchFilter({this.tag, required this.value});

  static List<SearchFilter> parseSearchQuery(String query) {
    final filters = <SearchFilter>[];

    for (final part in query.split(',')) {
      final term = part.trim();

      if (term.isEmpty) {
        continue;
      }

      final separator = term.indexOf(':');

      if (separator == -1) {
        // No tag specified, so search the filename.
        filters.add(SearchFilter(value: term.toLowerCase()));

        continue;
      }

      final tag = term.substring(0, separator).trim().toLowerCase();
      final value = term.substring(separator + 1).trim().toLowerCase();

      if (tag.isEmpty || value.isEmpty) {
        continue;
      }

      filters.add(SearchFilter(tag: tag, value: value));
    }

    return filters;
  }

  static bool matchesSearch(Audio audio, List<SearchFilter> filters) {
    if (filters.isEmpty) {
      return true;
    }

    return filters.every((filter) {
      if (filter.tag == null) {
        return audio.name().toLowerCase().contains(filter.value);
      }

      final value = audio.tags[filter.tag!];

      if (value == null) {
        return false;
      }

      return value.toString().toLowerCase().contains(filter.value);
    });
  }
}
