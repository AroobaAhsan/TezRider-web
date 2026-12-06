import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'admin_rider_finance_tab.dart';
import 'admin_vendor_finance_tab.dart';

/// Admin > Finance with a Vendors / Riders switch.
class AdminFinanceTab extends StatefulWidget {
  const AdminFinanceTab({super.key});
  @override
  State<AdminFinanceTab> createState() => _AdminFinanceTabState();
}

class _AdminFinanceTabState extends State<AdminFinanceTab> {
  int _view = 0; // 0 vendors, 1 riders

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(wide ? 20 : 16, 12, wide ? 20 : 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: AppColors.primary,
                selectedForegroundColor: Colors.white,
                foregroundColor: AppColors.textSecondary,
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
              ),
              segments: const [
                ButtonSegment(value: 0, icon: Icon(Icons.storefront_rounded, size: 18), label: Text('Vendors')),
                ButtonSegment(value: 1, icon: Icon(Icons.two_wheeler_rounded, size: 18), label: Text('Riders')),
              ],
              selected: {_view},
              onSelectionChanged: (s) => setState(() => _view = s.first),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _view,
            children: const [AdminVendorFinanceTab(), AdminRiderFinanceTab()],
          ),
        ),
      ],
    );
  }
}
