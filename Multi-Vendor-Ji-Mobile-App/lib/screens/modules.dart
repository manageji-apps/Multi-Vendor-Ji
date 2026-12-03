import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Sellers', const Color(0xFF2F6AE0), () => Perms.canRead(tSeller), () => EntityListScreen(spec: specSeller)),
      Module(Icons.receipt_long_rounded, 'Seller catalogue', const Color(0xFF2EA66B), () => Perms.canRead(tProduct), () => EntityListScreen(spec: specProduct)),
      Module(Icons.inventory_2_rounded, 'Orders and sub-orders', const Color(0xFFF08A24), () => Perms.canRead(tOrder), () => EntityListScreen(spec: specOrder, prefill: {'orderDate': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Commission and payouts', const Color(0xFF8B6CF0), () => Perms.canRead(tPayout), () => EntityListScreen(spec: specPayout)),
      Module(Icons.assignment_rounded, 'Returns and disputes', const Color(0xFFE5484D), () => Perms.canRead(tDispute), () => EntityListScreen(spec: specDispute, prefill: {'reqDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tSeller)) (Icons.people_alt_rounded, 'Add seller', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specSeller)),
      if (Perms.canWrite(tProduct)) (Icons.receipt_long_rounded, 'Add product', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specProduct)),
      if (Perms.canWrite(tOrder)) (Icons.inventory_2_rounded, 'Add order', const Color(0xFFF08A24), () => EntityEditScreen(spec: specOrder, prefill: {'orderDate': dateStr(today())})),
      if (Perms.canWrite(tPayout)) (Icons.event_note_rounded, 'Add payout', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specPayout)),
      if (Perms.canWrite(tDispute)) (Icons.assignment_rounded, 'Add return / dispute', const Color(0xFFE5484D), () => EntityEditScreen(spec: specDispute, prefill: {'reqDate': dateStr(today())})),

    ];
