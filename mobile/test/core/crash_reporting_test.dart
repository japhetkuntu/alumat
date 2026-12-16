import 'package:alumunion_app/core/crash/crash_reporting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a reset link never reaches a crash report', () {
    final out = scrubReport(
      'Failed on https://demo.alumunion.com/reset-password?token=abc123 today',
    );
    expect(out, 'Failed on [link] today');
  });

  test('neither does an email address', () {
    expect(scrubReport('No account for ama.mensah@example.com'), 'No account for [email]');
  });

  test('nor a token on its own', () {
    expect(scrubReport('bad request token=abc123&x=1'), 'bad request [secret]&x=1');
  });

  test('ordinary messages are left alone', () {
    expect(
      scrubReport('Null check operator used on a null value'),
      'Null check operator used on a null value',
    );
  });
}
