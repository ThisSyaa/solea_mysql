import 'package:flutter/widgets.dart';

/// Login Google tidak ada di versi MySQL (alur login memakai REST API + JWT).
/// Widget dibuat kosong supaya halaman login/register tidak perlu diubah.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
