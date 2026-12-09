import 'package:financepilot/app/bootstrap.dart';

/// Flavor comes from `--dart-define-from-file=config/<flavor>.json`
/// and the Android `--flavor` must match it.
Future<void> main() => bootstrap();
