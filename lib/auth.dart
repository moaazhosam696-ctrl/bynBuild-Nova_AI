import 'package:google_sign_in/google_sign_in.dart';
import 'data.dart';

final _gsi = GoogleSignIn(scopes: const ['email']);

/// يفتح نافذة اختيار حساب جوجل. يرجع null إذا ألغى المستخدم.
Future<Account?> googleSignIn() async {
  final u = await _gsi.signIn();
  if (u == null) return null;
  return Account(u.id, u.email, u.displayName ?? u.email, u.photoUrl);
}

Future<void> googleSignOut() async {
  try {
    await _gsi.signOut();
  } catch (_) {}
}
