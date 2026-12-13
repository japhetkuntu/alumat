import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  LinkKind kind(String url) => kindOf(Uri.parse(url));

  test('each kind of link goes to its own viewer', () {
    expect(kind('https://www.ifc.org/doc/2007-mining-ehs-guidelines-en.pdf'), LinkKind.pdf);
    expect(kind('https://cdn.example.org/photos/agm-2026.JPG'), LinkKind.image);
    expect(
      kind('https://images.unsplash.com/photo-1503387762-592deb58ef4e?w=1200'),
      LinkKind.image,
    );
    expect(kind('https://cdn.example.org/talks/keynote.mp4'), LinkKind.video);
    expect(kind('https://cdn.example.org/forms/membership.docx'), LinkKind.file);
    expect(kind('https://www.ghie.org.gh/'), LinkKind.web);
    expect(kind('https://www.ghie.org.gh/about.us/members'), LinkKind.web);
  });

  test('calls, emails and app links are the only ones the phone opens itself', () {
    expect(kind('tel:+233241234567'), LinkKind.system);
    expect(kind('mailto:secretary@example.org'), LinkKind.system);
    expect(kind('https://www.linkedin.com/in/ama-member'), LinkKind.web);
  });

  test('YouTube and Vimeo links play in the app through their players', () {
    final watch = embedFor(Uri.parse('https://www.youtube.com/watch?v=Ks-_Mh1QhMc&t=90s'))!;
    expect(watch.host, 'www.youtube-nocookie.com');
    expect(watch.path, '/embed/Ks-_Mh1QhMc');
    expect(watch.queryParameters['playsinline'], '1');
    expect(watch.queryParameters['start'], '90');

    expect(embedFor(Uri.parse('https://youtu.be/HAnw168huqA'))!.path, '/embed/HAnw168huqA');
    expect(
      embedFor(Uri.parse('https://m.youtube.com/shorts/eIho2S0ZahI'))!.path,
      '/embed/eIho2S0ZahI',
    );
    expect(
      embedFor(Uri.parse('https://vimeo.com/76979871'))!.toString(),
      startsWith('https://player.vimeo.com/video/76979871'),
    );
    expect(kind('https://youtu.be/HAnw168huqA'), LinkKind.video);

    expect(embedFor(Uri.parse('https://www.youtube.com/@TED')), isNull);
    expect(embedFor(Uri.parse('https://vimeo.com/channels/staffpicks')), isNull);
  });
}
