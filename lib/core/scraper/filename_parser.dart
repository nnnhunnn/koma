/// Pure Dart filename parser for extracting clean title, year, season/episode,
/// resolution, and HDR tags without touching video streams.
class ParsedMediaName {
  const ParsedMediaName({
    required this.cleanTitle,
    this.year,
    this.season,
    this.episode,
    this.resolution,
    this.hdrTag,
  });

  final String cleanTitle;
  final int? year;
  final int? season;
  final int? episode;
  final String? resolution;
  final String? hdrTag;

  bool get isSeries => season != null || episode != null;
}

class FilenameParser {
  const FilenameParser._();

  static final _extRegex = RegExp(r'\.[a-zA-Z0-9]{2,4}$');
  static final _seasonEpRegex = RegExp(
    r'[.\s_\-\[]?(?:S(\d{1,2})E(\d{1,3})|(\d{1,2})x(\d{1,3}))',
    caseSensitive: false,
  );
  static final _yearRegex = RegExp(r'(?:^|[\s._(\[])((?:19|20)\d{2})(?:[\s._)\]]|$)');
  static final _resRegex = RegExp(r'\b(2160p|4k|1080p|720p|480p)\b', caseSensitive: false);
  static final _hdrRegex = RegExp(
    r'\b(DoVi|DV|Dolby\.?Vision|HDR10\+|HDR10|HDR|HLG|10bit)\b',
    caseSensitive: false,
  );
  static final _noiseCutRegex = RegExp(
    r'\b(2160p|4k|1080p|720p|BluRay|BDRip|REMUX|WEB-DL|WEBRip|HDTV|x264|x265|HEVC|H\.?264|H\.?265|AAC|DTS|TrueHD|Atmos|DoVi|HDR10|HDR|10bit)\b.*',
    caseSensitive: false,
  );

  static ParsedMediaName parse(String filename) {
    var working = filename.replaceAll(_extRegex, '');

    final resMatch = _resRegex.firstMatch(working);
    final resolution = resMatch?.group(1)?.toUpperCase().replaceAll('2160P', '4K');

    final hdrMatch = _hdrRegex.firstMatch(working);
    final hdrTag = hdrMatch?.group(1)?.toUpperCase();

    int? season;
    int? episode;
    final seMatch = _seasonEpRegex.firstMatch(working);
    if (seMatch != null) {
      season = int.tryParse(seMatch.group(1) ?? seMatch.group(3) ?? '');
      episode = int.tryParse(seMatch.group(2) ?? seMatch.group(4) ?? '');
      working = working.substring(0, seMatch.start);
    }

    int? year;
    final yearMatch = _yearRegex.firstMatch(working);
    if (yearMatch != null) {
      year = int.tryParse(yearMatch.group(1) ?? '');
      working = working.substring(0, yearMatch.start);
    }

    working = working.replaceAll(_noiseCutRegex, '');
    working = working
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'[._]+'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();

    return ParsedMediaName(
      cleanTitle: working.isEmpty ? filename : working,
      year: year,
      season: season,
      episode: episode,
      resolution: resolution,
      hdrTag: hdrTag,
    );
  }
}
