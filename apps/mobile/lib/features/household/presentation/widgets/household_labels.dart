import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/l10n/app_localizations.dart';

extension HouseholdRoleLabel on HouseholdRole {
  String label(AppLocalizations l) => switch (this) {
    HouseholdRole.owner => l.roleOwner,
    HouseholdRole.admin => l.roleAdmin,
    HouseholdRole.member => l.roleMember,
    HouseholdRole.viewer => l.roleViewer,
  };
}

extension RelationshipLabel on Relationship {
  String label(AppLocalizations l) => switch (this) {
    Relationship.self => l.relSelf,
    Relationship.spouse => l.relSpouse,
    Relationship.partner => l.relPartner,
    Relationship.child => l.relChild,
    Relationship.parent => l.relParent,
    Relationship.other => l.relOther,
  };
}

/// User-facing text for any error thrown by household actions.
String householdErrorMessage(AppLocalizations l, Object error) =>
    switch (error) {
      HouseholdFailure(kind: HouseholdFailureKind.notAllowed) =>
        l.householdErrorNotAllowed,
      HouseholdFailure(kind: HouseholdFailureKind.invalidInvitation) =>
        l.householdErrorInvalidInvitation,
      HouseholdFailure(kind: HouseholdFailureKind.wrongEmail) =>
        l.householdErrorWrongEmail,
      HouseholdFailure(kind: HouseholdFailureKind.network) =>
        l.authErrorNetwork,
      _ => l.authErrorUnknown,
    };
