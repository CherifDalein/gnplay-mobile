/// Une qualité proposée par le manifeste HLS maître (`#EXT-X-STREAM-INF`).
class HlsVariant {
  const HlsVariant({
    required this.height,
    required this.bandwidth,
    required this.url,
  });

  /// Hauteur en pixels (720 pour « 720p »), 0 si le manifeste n'en donne pas.
  final int height;
  final int bandwidth;

  /// URL absolue de la playlist de cette qualité.
  final Uri url;

  String get label =>
      height > 0 ? '${height}p' : '${(bandwidth / 1000).round()} kb/s';
}

/// Extrait les qualités d'un manifeste maître, de la plus haute à la plus
/// basse. Retourne une liste vide s'il y a moins de deux qualités (rien à
/// choisir) ou si ce n'est pas un manifeste maître. Les URI relatives sont
/// résolues par rapport à [master].
List<HlsVariant> parseHlsVariants(String body, Uri master) {
  final lines = body.split(RegExp(r'\r?\n')).map((l) => l.trim()).toList();
  final variants = <HlsVariant>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;
    final attrs = line.substring('#EXT-X-STREAM-INF:'.length);
    // L'URI est la prochaine ligne qui n'est ni vide ni un commentaire.
    String? uri;
    for (var j = i + 1; j < lines.length; j++) {
      if (lines[j].isEmpty || lines[j].startsWith('#')) continue;
      uri = lines[j];
      break;
    }
    if (uri == null) continue;
    final resolution = RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(attrs);
    final bandwidth = RegExp(r'(?:^|,)BANDWIDTH=(\d+)').firstMatch(attrs);
    variants.add(
      HlsVariant(
        height: int.tryParse(resolution?.group(1) ?? '') ?? 0,
        bandwidth: int.tryParse(bandwidth?.group(1) ?? '') ?? 0,
        url: _withToken(master.resolve(uri), master),
      ),
    );
  }
  if (variants.length < 2) return const [];
  variants.sort((a, b) {
    final byHeight = b.height.compareTo(a.height);
    return byHeight != 0 ? byHeight : b.bandwidth.compareTo(a.bandwidth);
  });
  return variants;
}

/// Le backend réécrit les URI du manifeste avec le jeton de session ; si l'une
/// d'elles l'avait oublié, on le reprend du manifeste maître.
Uri _withToken(Uri url, Uri master) {
  final token = master.queryParameters['token'];
  if (token == null || url.queryParameters.containsKey('token')) return url;
  return url.replace(queryParameters: {...url.queryParameters, 'token': token});
}
