import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:keyhole/src/pages/home_page.dart';
import 'package:keyhole/src/providers/analysis_provider.dart';
import 'package:keyhole/src/theme/app_theme.dart';
import 'package:keyhole/src/theme/appearance.dart';

class RCSpy extends StatelessWidget {
  const RCSpy({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AnalysisProvider>(
      create: (_) => AnalysisProvider()..loadPackages(),
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[
          Appearance.mode,
          Appearance.accent,
        ]),
        builder: (BuildContext context, _) => MaterialApp(
          title: 'Keyhole',
          debugShowCheckedModeBanner: false,
          themeMode: Appearance.mode.value,
          theme: AppTheme.light(Appearance.accent.value.seed),
          darkTheme: AppTheme.dark(Appearance.accent.value.seed),
          builder: (BuildContext context, Widget? child) {
            final MediaQueryData mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: mq.textScaler.clamp(maxScaleFactor: 1.3),
              ),
              child: child!,
            );
          },
          home: const HomePage(),
        ),
      ),
    );
  }
}
