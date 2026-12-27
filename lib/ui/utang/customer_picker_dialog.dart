import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../domain/utang/customer.dart';
import '../../domain/utang/customer_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'customer_form_dialog.dart';

/// Lets the user pick (or create) the customer an utang sale belongs to.
Future<Customer?> showCustomerPickerDialog(
  BuildContext context, {
  int? selectedId,
}) {
  return showDialog<Customer>(
    context: context,
    builder: (_) => _CustomerPickerDialog(selectedId: selectedId),
  );
}

class _CustomerPickerDialog extends StatefulWidget {
  const _CustomerPickerDialog({this.selectedId});

  final int? selectedId;

  @override
  State<_CustomerPickerDialog> createState() => _CustomerPickerDialogState();
}

class _CustomerPickerDialogState extends State<_CustomerPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  List<CustomerAccount> _accounts = [];
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    var accounts = <CustomerAccount>[];
    try {
      accounts = await CustomerController.instance.getAccounts();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _accounts = accounts;
      _loading = false;
    });
  }

  Future<void> _addCustomer() async {
    final created = await showCustomerFormDialog(context);
    if (created != null && mounted) {
      Navigator.of(context).pop(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final keyword = _search.trim().toLowerCase();
    final filtered = keyword.isEmpty
        ? _accounts
        : _accounts
              .where(
                (a) =>
                    a.customer.name.toLowerCase().contains(keyword) ||
                    a.customer.phone.toLowerCase().contains(keyword),
              )
              .toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  const IconBadge(
                    icon: Icons.handshake_rounded,
                    color: AppColors.amber,
                    size: 42,
                    radius: 13,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Select Customer',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'Whose utang is this sale for?',
                          style: TextStyle(fontSize: 12, color: surface.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'New customer',
                    onPressed: _addCustomer,
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    color: AppColors.amber,
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: surface.muted),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _search = value),
                style: TextStyle(fontSize: 14, color: surface.text),
                decoration: surface
                    .inputDecoration(
                      hint: 'Search customer...',
                      icon: Icons.search_rounded,
                      dense: true,
                    )
                    .copyWith(
                      suffixIcon: _search.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: surface.muted,
                              ),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _search = '');
                              },
                            ),
                    ),
              ),
            ),
            Divider(height: 1, color: surface.border),
            Flexible(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _accounts.isEmpty
                  ? _emptyState(surface)
                  : filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No customers match your search.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: surface.muted),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: surface.border, indent: 64),
                      itemBuilder: (context, index) =>
                          _customerRow(surface, filtered[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(AppSurface surface) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_search_rounded, size: 44, color: surface.faint),
          const SizedBox(height: 8),
          Text(
            'No customers yet',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: surface.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add a customer to record this utang.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: surface.muted),
          ),
          const SizedBox(height: 14),
          PosButton(
            label: 'Add Customer',
            icon: Icons.person_add_alt_1_rounded,
            color: AppColors.amber,
            height: 44,
            onPressed: _addCustomer,
          ),
        ],
      ),
    );
  }

  Widget _customerRow(AppSurface surface, CustomerAccount account) {
    final customer = account.customer;
    final selected = customer.id == widget.selectedId;
    final initial = customer.name.isEmpty
        ? '?'
        : customer.name.trim().substring(0, 1).toUpperCase();
    final amberFg = surface.isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    return InkWell(
      onTap: () => Navigator.of(context).pop(customer),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: surface.tint(AppColors.amber, 0.16),
                shape: BoxShape.circle,
              ),
              child: Text(
                initial,
                style: TextStyle(
                  color: amberFg,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: surface.text,
                    ),
                  ),
                  if (customer.phone.isNotEmpty)
                    Text(
                      customer.phone,
                      style: TextStyle(fontSize: 11.5, color: surface.muted),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  peso(account.balance),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: account.hasBalance ? amberFg : surface.muted,
                  ),
                ),
                Text(
                  account.hasBalance ? 'utang' : 'clear',
                  style: TextStyle(fontSize: 10, color: surface.muted),
                ),
              ],
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.amber,
                size: 20,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
