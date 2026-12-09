import 'package:financepilot/core/money/currency.dart';
import 'package:flutter/foundation.dart';

/// Values match the `household_role` enum in Postgres.
enum HouseholdRole {
  owner,
  admin,
  member,
  viewer;

  static HouseholdRole parse(String value) =>
      values.firstWhere((r) => r.name == value, orElse: () => viewer);

  /// Can edit household settings, members and invitations.
  bool get canManage => this == owner || this == admin;

  /// Can create and edit accounts and movements.
  bool get canWrite => this != viewer;

  /// Roles that can be given through an invitation or a role change.
  static const List<HouseholdRole> assignable = [admin, member, viewer];
}

/// Values match the `member_relationship` enum in Postgres.
enum Relationship {
  self,
  spouse,
  partner,
  child,
  parent,
  other;

  static Relationship parse(String value) =>
      values.firstWhere((r) => r.name == value, orElse: () => other);
}

@immutable
class Household {
  const new({
    required this.id,
    required this.name,
    required this.baseCurrency,
    required this.ownerId,
    required this.myRole,
  });

  final String id;
  final String name;
  final Currency baseCurrency;
  final String ownerId;
  final HouseholdRole myRole;

  @override
  bool operator ==(Object other) =>
      other is Household &&
      other.id == id &&
      other.name == name &&
      other.baseCurrency == baseCurrency &&
      other.myRole == myRole;

  @override
  int get hashCode => Object.hash(id, name, baseCurrency, myRole);
}

class HouseholdMember {
  const new({
    required this.userId,
    required this.role,
    required this.relationship,
    this.firstName = '',
    this.lastName = '',
    this.email,
  });

  final String userId;
  final HouseholdRole role;
  final Relationship relationship;
  final String firstName;
  final String lastName;
  final String? email;

  String get displayName {
    final full = '$firstName $lastName'.trim();
    return full.isNotEmpty ? full : (email ?? '');
  }
}

class HouseholdInvitation {
  const new({
    required this.id,
    required this.email,
    required this.role,
    required this.relationship,
    required this.expiresAt,
  });

  final String id;
  final String email;
  final HouseholdRole role;
  final Relationship relationship;
  final DateTime expiresAt;
}

/// Failures the household screens explain to the user.
enum HouseholdFailureKind {
  notAllowed,
  invalidInvitation,
  wrongEmail,
  network,
  unknown,
}

class HouseholdFailure implements Exception {
  const new(this.kind, [this.detail]);

  final HouseholdFailureKind kind;
  final String? detail;

  @override
  String toString() => 'HouseholdFailure($kind, $detail)';
}
