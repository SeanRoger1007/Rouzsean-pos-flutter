import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../domain/utang/customer.dart';
import '../../domain/utang/customer_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pos_page_state.dart';
import 'customer_detail_page.dart';
import 'customer_form_dialog.dart';

/// Utang ledger: customers who buy on credit (utang), their outstanding
/// balances, and the payments that settle them.
class UtangPage extends StatefulWidget {
  const UtangPage({super.key});

  @override
  State<UtangPage> createState() => _UtangPageState();
}

class _UtangPageState extends State<UtangPage> with PosPageState {
  final TextEditingController _searchController = TextEditingController();
  List<CustomerAccount> _accounts = [];
  bool _loaded = false;
  String _search = '';

  static const List<Color> _avatarPalette = [
    AppColors.amber,
    AppColors.rose,
    AppColors.violet,
    AppColors.cyan,
    AppColors.emerald,
    AppColors.indigo,
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final token = beginLoad();
    try {
      final accounts = await CustomerController.instance.getAccounts();
      if (!isCurrent(token)) return;
      setState(() {
        _accounts = accounts;
        _loaded = true;
      });
    } catch (e) {
      debugPrint('Utang reload failed: $e');
    }
  }

  Future<void> _addCustomer() async {
    final created = await showCustomerFormDialog(context);
    if (created != null && mounted) app.refreshAll();
  }

  Future<void> _openCustomer(CustomerAccount account) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerDetailPage(customerId: account.customer.id),
      ),
    );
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
    var totalOutstanding = 0.0;
    var withBalance = 0;
    for (final a in _accounts) {
      if (a.hasBalance) {
        totalOutstanding += a.balance;
        withBalance++;
      }
    }

    return Material(
      color: surface.bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconBadge(
                  icon: Icons.handshake_rounded,
                  color: AppColors.amber,
                  size: 42,
                  radius: 13,
                  gradient: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Utang Ledger',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: surface.text,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Customer credit & payments',
                        style: TextStyle(fontSize: 12, color: surface.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PosButton(
                  label: 'Add Customer',
                  icon: Icons.person_add_alt_1_rounded,
                  color: AppColors.indigo,
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  onPressed: _addCustomer,
                  textStyle: const TextStyle(fontSize: 12.5),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: AppGradients.amber,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.amber.withValues(alpha: 0.3),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.request_quote_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TOTAL OUTSTANDING UTANG',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '$withBalance customer${withBalance == 1 ? '' : 's'} with unpaid utang',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            peso(totalOutstanding),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _search = value),
              style: TextStyle(fontSize: 14, color: surface.text),
              decoration: surface
                  .inputDecoration(
                    hint: 'Search customer or phone...',
                    icon: Icons.search_rounded,
                    dense: true,
                  )
                  .copyWith(
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    suffixIcon: _searchController.text.isEmpty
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
            const SizedBox(height: 12),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : _accounts.isEmpty
                  ? _emptyState(surface)
                  : filtered.isEmpty
                  ? Center(
                      child: Text(
                        'No customers match your search.',
                        style: TextStyle(color: surface.muted, fontSize: 13),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 20),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final account = filtered[index];
                        final colorIndex =
                            account.customer.name.codeUnits.fold<int>(
                              0,
                              (sum, code) => sum + code,
                            ) %
                            _avatarPalette.length;
                        return _customerCard(
                          surface,
                          account,
                          _avatarPalette[colorIndex],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(AppSurface surface) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.handshake_rounded, size: 52, color: surface.faint),
            const SizedBox(height: 10),
            Text(
              'No customers yet',
              style: TextStyle(
                color: surface.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Add a customer to start tracking utang (credit) sales.',
              textAlign: TextAlign.center,
              style: TextStyle(color: surface.muted, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _customerCard(
    AppSurface surface,
    CustomerAccount account,
    Color accent,
  ) {
    final customer = account.customer;
    final initial = customer.name.isEmpty
        ? '?'
        : customer.name.trim().substring(0, 1).toUpperCase();
    final amberFg = surface.isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    final subtitle = customer.phone.isNotEmpty
        ? customer.phone
        : (account.hasBalance ? 'Utang outstanding' : 'No outstanding balance');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        padding: const EdgeInsets.all(12),
        radius: 18,
        onTap: () => _openCustomer(account),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: account.hasBalance
                    ? AppGradients.forColor(accent)
                    : null,
                color: account.hasBalance ? null : surface.field,
                shape: BoxShape.circle,
              ),
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: account.hasBalance ? Colors.white : surface.muted,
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
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: surface.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: surface.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 108),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      peso(account.balance),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: account.hasBalance ? amberFg : AppColors.success,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  PillChip(
                    label: account.hasBalance ? 'UTANG' : 'CLEAR',
                    color: account.hasBalance
                        ? AppColors.amber
                        : AppColors.success,
                    fontSize: 8.5,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: surface.faint),
          ],
        ),
      ),
    );
  }
}
