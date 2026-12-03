import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Sellers', 'Sellers by status', 'Overdue sellers', 'Seller catalogue', 'Seller catalogue by status', 'Overdue seller catalogue', 'Orders and sub-orders', 'Orders and sub-orders by status', 'Orders and sub-orders by seller', 'Overdue orders and sub-orders', 'Commission and payouts', 'Commission and payouts by status', 'Overdue commission and payouts', 'Returns and disputes', 'Returns and disputes by status', 'Overdue returns and disputes'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Sellers':
      final rows = [for (final x in await Store.sorted(tSeller)) if (true) [x.s('business'), x.s('mobile'), x.s('kyc'), x.s('bank'), x.s('category'), x.s('commissionPct')]];
      return ReportTable(name, ['Business', 'Mobile', 'KYC details', 'Bank', 'Category', 'Commission %'], rows, notes: []);
    case 'Sellers by status':
      final rs = [for (final x in await Store.list(tSeller)) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue sellers':
      final rows = [for (final x in await Store.sorted(tSeller)) if ((sellerAlert(x) == 3)) [x.s('business'), x.s('mobile'), x.s('kyc'), x.s('bank'), x.s('category'), x.s('commissionPct')]];
      return ReportTable(name, ['Business', 'Mobile', 'KYC details', 'Bank', 'Category', 'Commission %'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Seller catalogue':
      final rows = [for (final x in await Store.sorted(tProduct)) if (true) [x.s('sellerName'), x.s('name'), x.s('price'), x.s('stock'), x.s('quality'), x.s('status')]];
      return ReportTable(name, ['Seller', 'Name', 'Price', 'Stock', 'Quality', 'Status'], rows, notes: []);
    case 'Seller catalogue by status':
      final rs = [for (final x in await Store.list(tProduct)) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue seller catalogue':
      final rows = [for (final x in await Store.sorted(tProduct)) if ((productAlert(x) == 3)) [x.s('sellerName'), x.s('name'), x.s('price'), x.s('stock'), x.s('quality'), x.s('status')]];
      return ReportTable(name, ['Seller', 'Name', 'Price', 'Stock', 'Quality', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Orders and sub-orders':
      final rows = [for (final x in await Store.sorted(tOrder)) if (r.has(x.s('orderDate'))) [x.s('no'), x.s('sellerName'), x.s('customer'), d(x, 'orderDate'), d(x, 'shipBy'), x.s('amount'), x.s('shipping')]];
      return ReportTable(name, ['No', 'Seller', 'Customer', 'Order date', 'Ship by', 'Amount', 'Shipping'], rows, notes: []);
    case 'Orders and sub-orders by status':
      final rs = [for (final x in await Store.list(tOrder)) if (r.has(x.s('orderDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Orders and sub-orders by seller':
      final rs = [for (final x in await Store.list(tOrder)) if (r.has(x.s('orderDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('sellerName').isEmpty ? '(none)' : x.s('sellerName'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('amount')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Seller', 'Count', 'Amount'], rows, notes: [r.label]);
    case 'Overdue orders and sub-orders':
      final rows = [for (final x in await Store.sorted(tOrder)) if (r.has(x.s('orderDate')) && (orderAlert(x) == 3)) [x.s('no'), x.s('sellerName'), x.s('customer'), d(x, 'orderDate'), d(x, 'shipBy'), x.s('amount'), x.s('shipping')]];
      return ReportTable(name, ['No', 'Seller', 'Customer', 'Order date', 'Ship by', 'Amount', 'Shipping'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Commission and payouts':
      final rows = [for (final x in await Store.sorted(tPayout)) if (r.has(x.s('payDate'))) [x.s('no'), x.s('sellerName'), x.s('cycle'), d(x, 'payDate'), x.s('gross'), x.s('commission'), x.s('fee')]];
      return ReportTable(name, ['No', 'Seller', 'Cycle', 'Pay date', 'Gross', 'Commission', 'Fee'], rows, notes: []);
    case 'Commission and payouts by status':
      final rs = [for (final x in await Store.list(tPayout)) if (r.has(x.s('payDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue commission and payouts':
      final rows = [for (final x in await Store.sorted(tPayout)) if (r.has(x.s('payDate')) && (payoutAlert(x) == 3)) [x.s('no'), x.s('sellerName'), x.s('cycle'), d(x, 'payDate'), x.s('gross'), x.s('commission'), x.s('fee')]];
      return ReportTable(name, ['No', 'Seller', 'Cycle', 'Pay date', 'Gross', 'Commission', 'Fee'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Returns and disputes':
      final rows = [for (final x in await Store.sorted(tDispute)) if (r.has(x.s('reqDate'))) [x.s('no'), x.s('orderName'), d(x, 'reqDate'), x.s('kind'), x.s('reason'), x.s('decision'), x.s('refund')]];
      return ReportTable(name, ['No', 'Order', 'Req date', 'Kind', 'Reason', 'Decision', 'Refund'], rows, notes: []);
    case 'Returns and disputes by status':
      final rs = [for (final x in await Store.list(tDispute)) if (r.has(x.s('reqDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue returns and disputes':
      final rows = [for (final x in await Store.sorted(tDispute)) if (r.has(x.s('reqDate')) && (disputeAlert(x) == 3)) [x.s('no'), x.s('orderName'), d(x, 'reqDate'), x.s('kind'), x.s('reason'), x.s('decision'), x.s('refund')]];
      return ReportTable(name, ['No', 'Order', 'Req date', 'Kind', 'Reason', 'Decision', 'Refund'], rows, notes: ['Records whose date has passed and which are not finished.']);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
