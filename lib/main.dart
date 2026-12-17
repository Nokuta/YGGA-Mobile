/*
Commentary for this file

App entry point. The database and upload folders are opened before runApp. The root widget listens to the session:
signed out shows the public catalog (PublicHome), signed in shows the shell for the user's role. Dark app bar and
yellow accent follow the YGGA web theme (Bootstrap dark navbar, warning-yellow buttons).
*/

import 'package:flutter/material.dart';

import 'data/repository.dart';
import 'state/session.dart';
import 'ui/catalog_page.dart';
import 'ui/shell.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await repo.init();
  runApp(const YggaApp());
}

class YggaApp extends StatelessWidget {
  const YggaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'YGGA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kDark, primary: kDark),
        scaffoldBackgroundColor: const Color(0xFFF4F5FA),
        appBarTheme: const AppBarTheme(backgroundColor: kDark, foregroundColor: Colors.white),
      ),
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.loggedIn ? const Shell() : const PublicHome(),
      ),
    );
  }
}
