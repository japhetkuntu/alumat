/// What a link points at, so the app can show it in the right viewer without leaving.
enum LinkKind {
  /// A web page, shown in the app's own browser.
  web,

  /// A PDF, shown page by page.
  pdf,

  /// A picture, shown full screen with zoom.
  image,

  /// A YouTube or Vimeo video, or a video file, played in the app.
  video,

  /// A Word, Excel or PowerPoint file, or any other download.
  file,

  /// A phone number, email address or another app's link. Only the phone's own app can open these.
  system,
}

/// A link to show, with what it is and the words to show above it.
class LinkTarget {
  LinkTarget(this.uri, {LinkKind? kind, this.title}) : kind = kind ?? kindOf(uri);

  final Uri uri;
  final LinkKind kind;

  /// What the member tapped ("Commonwealth Master's Scholarships"); the viewer shows it as its title.
  final String? title;

  /// A YouTube or Vimeo link as the address of its player, or null for any other link.
  Uri? get embed => embedFor(uri);
}

const _imageTypes = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'bmp'};
const _videoTypes = {'mp4', 'mov', 'm4v', 'webm'};
const _fileTypes = {'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'txt', 'rtf', 'zip', 'odt'};

/// Addresses a page uses for its own frames and scripts. They stay inside the web view.
const pageInternalSchemes = {'about', 'data', 'blob', 'javascript', 'srcdoc'};

/// Guesses what a link is from its address. Pictures from image hosts count as pictures.
LinkKind kindOf(Uri uri) {
  if (uri.scheme != 'http' && uri.scheme != 'https') return LinkKind.system;
  if (embedFor(uri) != null) return LinkKind.video;
  final path = uri.path.toLowerCase();
  final dot = path.lastIndexOf('.');
  final ext = dot < 0 || dot < path.lastIndexOf('/') ? '' : path.substring(dot + 1);
  if (ext == 'pdf') return LinkKind.pdf;
  if (_imageTypes.contains(ext) || uri.host == 'images.unsplash.com') return LinkKind.image;
  if (_videoTypes.contains(ext)) return LinkKind.video;
  if (_fileTypes.contains(ext)) return LinkKind.file;
  return LinkKind.web;
}

/// The player address for a YouTube or Vimeo link, so the video plays in the app instead of on the site.
Uri? embedFor(Uri uri) {
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^(www\.|m\.)'), '');
  String? youtube;
  if (host == 'youtube.com' || host == 'youtube-nocookie.com') {
    final parts = uri.pathSegments;
    if (parts.isNotEmpty && parts.first == 'watch') youtube = uri.queryParameters['v'];
    if (parts.length > 1 && {'embed', 'shorts', 'live', 'v'}.contains(parts.first)) {
      youtube = parts[1];
    }
  } else if (host == 'youtu.be' && uri.pathSegments.isNotEmpty) {
    youtube = uri.pathSegments.first;
  }
  if (youtube != null && RegExp(r'^[\w-]{6,}$').hasMatch(youtube)) {
    final start = uri.queryParameters['t'] ?? uri.queryParameters['start'];
    final seconds = int.tryParse(start?.replaceAll(RegExp(r's$'), '') ?? '');
    return Uri.https('www.youtube-nocookie.com', '/embed/$youtube', {
      'playsinline': '1',
      'rel': '0',
      'autoplay': '1',
      if (seconds != null) 'start': '$seconds',
    });
  }
  if (host == 'vimeo.com' && uri.pathSegments.isNotEmpty) {
    final id = uri.pathSegments.first;
    if (RegExp(r'^\d+$').hasMatch(id)) {
      return Uri.https('player.vimeo.com', '/video/$id', {'playsinline': '1', 'autoplay': '1'});
    }
  }
  return null;
}

/// YouTube's still for a video link, to show on a card before it plays. Vimeo needs an API call for one, so it has none.
Uri? videoThumbnailFor(Uri uri) {
  final embed = embedFor(uri);
  if (embed == null || embed.host != 'www.youtube-nocookie.com') return null;
  return Uri.https('i.ytimg.com', '/vi/${embed.pathSegments.last}/hqdefault.jpg');
}
