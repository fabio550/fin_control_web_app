import 'package:fin_control_web_app/infrastructure/json_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('starts a JSON download through the browser APIs', () {
    expect(() => downloadJsonExport('fin_control_test.json', '{"ok":true}'),
        returnsNormally);
  });
}
