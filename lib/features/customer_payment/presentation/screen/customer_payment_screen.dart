import 'package:flutter/material.dart';
import 'package:pos/shared/app_icon.dart';

import '../../../../config/format.dart';
import '../../../../shared/feature_ui.dart';
import '../../../../shared/receipt/customer_payments_pdf.dart';
import '../../../../shared/receipt/receipt_printer.dart';
import '../../../../shared/searchable_dropdown.dart';
import '../../../login/data/permissions.dart';
import '../../../login/presentation/access_scope.dart';
import '../../../sale_invoice/data/model/sale_invoice_refs.dart';
import '../../data/model/customer_payment_model.dart';
import '../provider/customer_payment_provider.dart';
import '../widget/customer_payment_form_dialog.dart';

/// Customer Payment module: money collected from a customer against their
/// outstanding balance, independent of any particular sale invoice.
class CustomerPaymentScreen extends StatefulWidget {
  const CustomerPaymentScreen({super.key, this.provider});

  static const String routeName = '/customer_payment';

  final CustomerPaymentProvider? provider;

  @override
  State<CustomerPaymentScreen> createState() => _CustomerPaymentScreenState();
}

class _CustomerPaymentScreenState extends State<CustomerPaymentScreen> {
  late final CustomerPaymentProvider _provider =
      widget.provider ?? CustomerPaymentProvider();

  /// Customer filter — null shows every customer's payments.
  int? _customerId;

  String _customerName(int id) => _provider.customers
      .firstWhere((c) => c.id == id,
          orElse: () => const CustomerRef(id: -1, name: ''))
      .name;

  List<CustomerPaymentModel> get _visible => _customerId == null
      ? _provider.items
      : [
          for (final p in _provider.items)
            if (p.customerId == _customerId) p
        ];

  /// Prints every payment received from the selected customer as one A4 PDF.
  Future<void> _printCustomerPayments() async {
    final id = _customerId;
    if (id == null) return;
    void fail(String message) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    }

    final payments = _visible;
    if (payments.isEmpty) return fail('No payments for this customer');
    await ReceiptPrinter.instance.printReceipt(
      context,
      buildCustomerPaymentsPdf(
        customerName: _customerName(id),
        currentDue: _provider.dueFor(id),
        payments: payments,
      ),
      onError: fail,
    );
  }

  @override
  void initState() {
    super.initState();
    _provider.load();
  }

  @override
  void dispose() {
    if (widget.provider == null) _provider.dispose();
    super.dispose();
  }

  Future<void> _openForm([CustomerPaymentModel? existing]) async {
    final result = await showDialog<CustomerPaymentModel>(
      context: context,
      builder: (_) => CustomerPaymentFormDialog(
        initial: existing,
        customers: _provider.customers,
        banks: _provider.banks,
        suggestNo: _provider.nextNumber,
      ),
    );
    if (result == null) return;
    final ok = await _provider.save(result);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment recorded')),
      );
    }
  }

  Future<void> _confirmDelete(CustomerPaymentModel p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete payment?'),
        content: Text(
            'Payment "${p.paymentNo.isEmpty ? p.customerName : p.paymentNo}" '
            'will be removed and added back to the customer\'s due amount.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes == true) await _provider.delete(p.id!);
  }

  @override
  Widget build(BuildContext context) {
    final access = AccessScope.of(context);
    final canAdd = access.can('customer_payment', PermAction.add);
    final canEdit = access.can('customer_payment', PermAction.edit);
    final canDelete = access.can('customer_payment', PermAction.delete);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Receive Payment'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const AppIcon(AppIcons.refresh),
            onPressed: _provider.load,
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: ListenableBuilder(
        listenable: _provider,
        builder: (context, _) {
          if (_provider.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_provider.error != null) {
            return ErrorState(message: _provider.error!, onRetry: _provider.load);
          }

          final dueCustomers =
              _provider.customers.where((c) => c.openingBalance > 0).length;
          final items = _visible;
          final selected = _customerId;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                child: StatCardRow(
                  cards: selected == null
                      ? [
                          StatCard(
                            title: 'Total collected',
                            subtitle: Fmt.money(_provider.totalCollected),
                            tint: const Color(0xFF2E7D32),
                          ),
                          StatCard(
                            title: 'Customers with dues',
                            subtitle: '$dueCustomers',
                            tint: const Color(0xFFC62828),
                          ),
                        ]
                      : [
                          StatCard(
                            title: 'Paid by ${_customerName(selected)} '
                                '(${items.length})',
                            subtitle: Fmt.money(items.fold<double>(
                                0, (a, p) => a + p.amount)),
                            tint: const Color(0xFF2E7D32),
                          ),
                          StatCard(
                            title: 'Current due',
                            subtitle: Fmt.money(_provider.dueFor(selected)),
                            tint: const Color(0xFFC62828),
                          ),
                        ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 20),
                  child: SectionCard(
                    padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
                    title: 'Payments',
                    subtitle: 'Amounts collected from customers against their due balance',
                    fillHeight: true,
                    trailing: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 260,
                          child: SearchableDropdown<int>(
                            items: [for (final c in _provider.customers) c.id],
                            value: selected,
                            itemLabel: _customerName,
                            hintText: 'All customers',
                            includeNull: true,
                            nullLabel: 'All customers',
                            onChanged: (id) =>
                                setState(() => _customerId = id),
                          ),
                        ),
                        if (selected != null)
                          OutlinedButton.icon(
                            onPressed:
                                items.isEmpty ? null : _printCustomerPayments,
                            icon: const AppIcon(AppIcons.print_outlined,
                                size: 16),
                            label: Text('Print (${items.length})'),
                          ),
                        if (canAdd)
                          FilledButton.icon(
                            onPressed: () => _openForm(),
                            icon: const AppIcon(AppIcons.add),
                            label: const Text('Receive Payment'),
                          ),
                      ],
                    ),
                    child: items.isEmpty
                        ? EmptyState(
                            icon: AppIcons.account_balance_wallet_outlined,
                            title: selected == null
                                ? 'No payments recorded yet'
                                : 'No payments from this customer',
                            actionLabel: canAdd ? 'Receive Payment' : null,
                            onAction: canAdd ? () => _openForm() : null,
                          )
                        : ScrollableTable(
                            flexColumn: 5, // Narration
                            columns: const [
                              DataColumn(label: Text('Payment #')),
                              DataColumn(label: Text('Date')),
                              DataColumn(label: Text('Customer')),
                              DataColumn(label: Text('Mode')),
                              DataColumn(label: Text('Amount'), numeric: true),
                              DataColumn(label: Text('Narration')),
                              DataColumn(label: Text('')),
                            ],
                            rows: [
                              for (final p in items)
                                DataRow(
                                  onSelectChanged:
                                      canEdit ? (_) => _openForm(p) : null,
                                  cells: [
                                    DataCell(Text(p.paymentNo,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600))),
                                    DataCell(Text(Fmt.date(p.date))),
                                    DataCell(Text(p.customerName)),
                                    DataCell(StatusPill(
                                      text: p.bankHeadId == null ? 'Cash' : 'Bank',
                                      color: p.bankHeadId == null
                                          ? Colors.teal
                                          : Colors.indigo,
                                    )),
                                    DataCell(Text(
                                      Fmt.money(p.amount, decimals: true),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    )),
                                    DataCell(Text(p.narration)),
                                    DataCell(RowActions(
                                      onEdit:
                                          canEdit ? () => _openForm(p) : null,
                                      onDelete: canDelete
                                          ? () => _confirmDelete(p)
                                          : null,
                                    )),
                                  ],
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
