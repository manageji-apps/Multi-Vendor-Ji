import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tSeller = 'seller';
const tProduct = 'product';
const tOrder = 'order';
const tPayout = 'payout';
const tDispute = 'dispute';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tSeller, tProduct, tOrder, tPayout, tDispute, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tSeller};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const sellerStatus = ['Applied', 'Active', 'Suspended'];
const productQuality = ['Pending', 'Passed', 'Failed'];
const productStatus = ['Pending approval', 'Approved', 'Rejected'];
const orderStatus = ['New', 'Packed', 'Shipped', 'Delivered', 'Cancelled', 'Returned'];
const payoutStatus = ['Pending', 'Disputed', 'Paid'];
const disputeKind = ['Return', 'Dispute', 'Refund'];
const disputeStatus = ['Open', 'Approved', 'Rejected', 'Refunded'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specSeller = Spec(
  type: tSeller, title: 'Seller', plural: 'Sellers', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('business', 'Business', FT.text, req: true),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('kyc', 'KYC details', FT.text),
    Fld('bank', 'Bank', FT.text),
    Fld('category', 'Category', FT.text),
    Fld('commissionPct', 'Commission %', FT.number, def: '10'),
    Fld('rating', 'Rating', FT.number),
    Fld('cancelRate', 'Cancellation %', FT.number),
    Fld('deliveryDays', 'Avg delivery days', FT.number),
    Fld('status', 'Status', FT.choice, opts: sellerStatus, def: 'Applied'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('business')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('category'), r.s('commissionPct'), r.s('status')]),
  statusKey: 'status',
  alert: (r) => sellerAlert(r),
  beforeSave: sellerBefore,
  actions: [
      RecAction('Approve', Icons.verified_rounded, (r) => r.s('status') == 'Applied', (r) => {'status': 'Active'}, roles: {'org_admin', 'mpadmin'}, ),
      RecAction('Suspend', Icons.block_rounded, (r) => r.s('status') == 'Active', (r) => {'status': 'Suspended'}, roles: {'org_admin', 'mpadmin'}, confirm: 'Suspend this seller?', ),
    ],
  children: [ChildDef(tProduct, 'sellerId', 'Catalogue'), ChildDef(tOrder, 'sellerId', 'Orders'), ChildDef(tPayout, 'sellerId', 'Payouts')],
);

final specProduct = Spec(
  type: tProduct, title: 'Product', plural: 'Seller catalogue', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('sellerId', 'Seller', FT.ref, ref: tSeller, req: true),
    Fld('name', 'Name', FT.text, req: true),
    Fld('price', 'Price', FT.money),
    Fld('stock', 'Stock', FT.number),
    Fld('quality', 'Quality', FT.choice, opts: productQuality, def: 'Pending'),
    Fld('status', 'Status', FT.choice, opts: productStatus, def: 'Pending approval'),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name'), r.s('sellerName')]),
  subtitleOf: (r) => _joinNonEmpty([(r.s('price').isEmpty ? '' : money(num_(r, 'price'))), r.s('stock'), r.s('status')]),
  statusKey: 'status',
  alert: (r) => productAlert(r),
  actions: [
      RecAction('Approve', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'Pending approval', (r) => {'status': 'Approved'}, roles: {'org_admin', 'mpadmin'}, ),
      RecAction('Reject', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Pending approval', (r) => {'status': 'Rejected'}, roles: {'org_admin', 'mpadmin'}, ),
    ],
);

final specOrder = Spec(
  type: tOrder, title: 'Order', plural: 'Orders and sub-orders', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('sellerId', 'Seller', FT.ref, ref: tSeller, req: true),
    Fld('customer', 'Customer', FT.text),
    Fld('orderDate', 'Order date', FT.date, req: true),
    Fld('shipBy', 'Ship by', FT.date),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('shipping', 'Shipping', FT.money),
    Fld('commission', 'Commission', FT.money),
    Fld('net', 'Net', FT.money),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('status', 'Status', FT.choice, opts: orderStatus, def: 'New'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('customer'), r.s('sellerName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('orderDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'SUB',
  dateKey: 'orderDate',
  descending: true,
  alert: (r) => orderAlert(r),
  beforeSave: orderBefore,
  actions: [
      RecAction('Packed', Icons.inventory_2_rounded, (r) => r.s('status') == 'New', (r) => {'status': 'Packed'}, roles: {'org_admin', 'mpadmin', 'support'}, ),
      RecAction('Shipped', Icons.local_shipping_rounded, (r) => r.s('status') == 'New' || r.s('status') == 'Packed', (r) => {'status': 'Shipped'}, roles: {'org_admin', 'mpadmin', 'support'}, ),
      RecAction('Delivered', Icons.task_alt, (r) => r.s('status') == 'Shipped', (r) => {'status': 'Delivered'}, roles: {'org_admin', 'mpadmin', 'support'}, ),
    ],
);

final specPayout = Spec(
  type: tPayout, title: 'Payout', plural: 'Commission and payouts', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('sellerId', 'Seller', FT.ref, ref: tSeller, req: true),
    Fld('cycle', 'Cycle', FT.text, req: true),
    Fld('payDate', 'Pay date', FT.date),
    Fld('gross', 'Gross', FT.money),
    Fld('commission', 'Commission', FT.money),
    Fld('fee', 'Fee', FT.money),
    Fld('adjustment', 'Adjustment', FT.money),
    Fld('net', 'Net', FT.money),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('status', 'Status', FT.choice, opts: payoutStatus, def: 'Pending'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('sellerName'), r.s('cycle')]),
  subtitleOf: (r) => _joinNonEmpty([(r.s('gross').isEmpty ? '' : money(num_(r, 'gross'))), (r.s('net').isEmpty ? '' : money(num_(r, 'net'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'PAY',
  dateKey: 'payDate',
  descending: true,
  alert: (r) => payoutAlert(r),
  beforeSave: payoutBefore,
  actions: [
      RecAction('Mark paid', Icons.payments_rounded, (r) => r.s('status') == 'Pending' || r.s('status') == 'Disputed', (r) => {'status': 'Paid', 'payDate': dateStr(today())}, roles: {'org_admin', 'mpadmin', 'accountant'}, ),
    ],
);

final specDispute = Spec(
  type: tDispute, title: 'Return / dispute', plural: 'Returns and disputes', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('orderId', 'Order', FT.ref, ref: tOrder, req: true),
    Fld('reqDate', 'Req date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: disputeKind, def: 'Return'),
    Fld('reason', 'Reason', FT.text),
    Fld('decision', 'Decision', FT.text),
    Fld('refund', 'Refund', FT.money),
    Fld('status', 'Status', FT.choice, opts: disputeStatus, def: 'Open'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('orderName'), r.s('kind')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('reqDate')), (r.s('refund').isEmpty ? '' : money(num_(r, 'refund'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'DSP',
  dateKey: 'reqDate',
  descending: true,
  alert: (r) => disputeAlert(r),
  actions: [
      RecAction('Approve', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'Open', (r) => {'status': 'Approved'}, roles: {'org_admin', 'mpadmin', 'support'}, ),
      RecAction('Reject', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Open', (r) => {'status': 'Rejected'}, roles: {'org_admin', 'mpadmin', 'support'}, ),
      RecAction('Refunded', Icons.payments_rounded, (r) => r.s('status') == 'Approved', (r) => {'status': 'Refunded'}, roles: {'org_admin', 'mpadmin', 'accountant'}, ),
    ],
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tSeller: specSeller,
  tProduct: specProduct,
  tOrder: specOrder,
  tPayout: specPayout,
  tDispute: specDispute,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  if (spec.type == tProduct && f.key == 'status' && !Perms.hasAny({'org_admin', 'mpadmin'})) return [for (final o in f.opts) if (o != 'Approved') o];
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


int sellerAlert(Rec r) => num_(r, 'cancelRate') > 10 || (num_(r, 'rating') > 0 && num_(r, 'rating') < 3) ? 3 : 1;

Future<Map<String, dynamic>?> sellerBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['business'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tSeller)).any((x) => x.s('business').toLowerCase() == '${d['business'] ?? ''}'.toLowerCase())) {
      _say('This business already exists.');
      return null;
    }
  }
  return d;
}

int productAlert(Rec r) => num_(r, 'stock') <= 0 ? 2 : 1;

int orderAlert(Rec r) {
  if ({'Shipped', 'Delivered', 'Cancelled', 'Returned'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('shipBy'), 1);
}

Map<String, dynamic> _calcOrder(Map<String, dynamic> d) {
  d['net'] = double.parse((_nv(d['amount'])+_nv(d['shipping'])-_nv(d['commission'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> orderBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  _calcOrder(d);
  return d;
}

int payoutAlert(Rec r) => r.s('status') == 'Disputed' ? 3 : (r.s('status') == 'Paid' ? 1 : dateAlert(r.s('payDate'), 3));

Map<String, dynamic> _calcPayout(Map<String, dynamic> d) {
  d['net'] = double.parse((_nv(d['gross'])-_nv(d['commission'])-_nv(d['fee'])+_nv(d['adjustment'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> payoutBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  _calcPayout(d);
  return d;
}

int disputeAlert(Rec r) {
  if ({'Rejected', 'Refunded', 'Approved'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('reqDate'), 0);
}