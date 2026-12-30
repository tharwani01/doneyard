import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/database.dart';
import 'data/repository.dart';
import 'ui/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Google Sans Flex'], text);
  });
  final repository = HabitRepository(AppDatabase.onDevice());
  runApp(DoneyardApp(repository: repository));
  // Undo for a deleted habit ends when the app closes, so erase it now.
  unawaited(repository.purgeDeleted());
}
