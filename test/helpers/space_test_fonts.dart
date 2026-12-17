import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_ski/theme/space_theme.dart';

Future<void> loadSpaceTestFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final loader = FontLoader(spaceFontFamily);
  for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
    loader.addFont(
      rootBundle.load(
        'assets/fonts/plus_jakarta_sans/PlusJakartaSans-$weight.ttf',
      ),
    );
  }
  await loader.load();
}
