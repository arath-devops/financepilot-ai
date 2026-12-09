import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';

/// Route guard as a pure function so it can be unit-tested.
/// Returns the location to go to, or null to stay.
String? authRedirect({required AuthStatus status, required Uri location}) {
  final path = location.path;
  switch (status) {
    case RecoveringPassword():
      return path == Routes.resetPassword ? null : Routes.resetPassword;
    case Unauthenticated():
      if (Routes.public.contains(path)) return null;
      // Session expired or never existed: go to login and come back afterwards.
      final from = path == Routes.resetPassword || path == '/'
          ? null
          : location.toString();
      return Uri(
        path: Routes.login,
        queryParameters: from == null ? null : {'from': from},
      ).toString();
    case Authenticated():
      if (Routes.public.contains(path) ||
          path == Routes.resetPassword ||
          path == '/') {
        final from = location.queryParameters['from'];
        return from != null && from.startsWith('/') && !from.startsWith('//')
            ? from
            : Routes.dashboard;
      }
      return null;
  }
}
