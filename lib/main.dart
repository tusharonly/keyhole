import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:keyhole/src/app.dart';
import 'package:keyhole/src/theme/appearance.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Runtime-fetched fonts aren't in the pubspec, so list their licence here.
  LicenseRegistry.addLicense(
    () => Stream<LicenseEntry>.value(
      const LicenseEntryWithLineBreaks(
        <String>['Google Sans Flex'],
        '''
Google Sans Flex is licensed under the SIL Open Font License, Version 1.1.
Copyright 2025 The Google Sans Flex Project Authors.
Full licence text: https://openfontlicense.org/open-font-license-official-text/''',
      ),
    ),
  );
  await Appearance.load();
  runApp(const RCSpy());
}
