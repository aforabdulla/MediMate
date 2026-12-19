/// Supabase connection settings.
///
/// Pass your own project values when running the app:
///
///   flutter run --dart-define=SUPABASE_URL=https://xyz.supabase.co \
///               --dart-define=SUPABASE_ANON_KEY=your-anon-key
///
/// or put them in a JSON file and use `--dart-define-from-file=env.json`.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'http://10.0.2.2:59621', // local `supabase start` from the Android emulator
  );

  /// Defaults to the public demo key that every local `supabase start` uses.
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0',
  );

  /// A dose still untaken this long after its time is marked Missed.
  static const missedAfter = Duration(minutes: 30);

  /// Second reminder (escalation) after the first one.
  static const secondReminderAfter = Duration(minutes: 10);

  /// Snooze length on the dose confirmation screen.
  static const snooze = Duration(minutes: 10);
}
