/// Where a video can be played from: a local file or an Android content URI.
class PlayableSource {
  /// Creates a source. Exactly one of [path] / [contentUri] is set.
  const PlayableSource.file(String this.path) : contentUri = null;

  /// A `content://` URI readable by the platform video player.
  const PlayableSource.content(Uri this.contentUri) : path = null;

  /// Absolute file path, or null.
  final String? path;

  /// Content URI, or null.
  final Uri? contentUri;
}
