// App 启动冒烟测试：验证外壳（底部三 Tab）与空态引导可正常构建
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:word_dictation/main.dart';

void main() {
  testWidgets('App 启动冒烟测试', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const WordDictationApp());
    await tester.pumpAndSettle();

    // 底部导航三个 Tab
    expect(find.text('背词'), findsWidgets);
    expect(find.text('词库'), findsWidgets);
    expect(find.text('错题'), findsWidgets);
    // 无词表时显示引导空态
    expect(find.text('去设置导入'), findsWidgets);
  });
}
