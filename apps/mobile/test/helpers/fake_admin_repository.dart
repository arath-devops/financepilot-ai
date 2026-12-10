import 'package:financepilot/features/admin/domain/admin.dart';

class FakeAdminRepository implements AdminRepository {
  new({this.admin = true, this.overview = const AdminOverview()});

  bool admin;
  AdminOverview overview;

  @override
  Future<bool> isAdmin() async => admin;

  @override
  Future<AdminOverview> load() async => overview;
}
