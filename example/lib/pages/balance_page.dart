import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// A banking home screen: balances that roll in like an odometer and
/// hide their length, an eye button that hides them all at once, and a
/// login code and a password that decrypt into place. Sample values.
class BalancePage extends StatefulWidget {
  const BalancePage({super.key});

  @override
  State<BalancePage> createState() => _BalancePageState();
}

class _BalancePageState extends State<BalancePage> {
  final _balances = SpoilerValueController();
  bool _large = true;

  @override
  void initState() {
    super.initState();
    _balances.addListener(_onBalances);
  }

  void _onBalances() => setState(() {});

  @override
  void dispose() {
    _balances.removeListener(_onBalances);
    _balances.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFFEEF6F5);
    final hidden = _balances.isHidden;
    return Scaffold(
      appBar: AppBar(title: const Text('Balance')),
      backgroundColor: Colors.white,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 12, 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0B3B40), Color(0xFF0F2427)],
              ),
            ),
            child: DefaultTextStyle(
              style: const TextStyle(color: ink),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Card balance',
                          style: TextStyle(fontSize: 14, color: Colors.white70),
                        ),
                      ),
                      IconButton(
                        tooltip: hidden ? 'Show balances' : 'Hide balances',
                        color: ink,
                        icon: Icon(
                          hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: _balances.toggle,
                      ),
                    ],
                  ),
                  // Scales down rather than overflow on narrow screens or
                  // with large text.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        SpoilerValue(
                          _large ? '84 250,17' : '1 200,00',
                          template: '## ###,##',
                          controller: _balances,
                          style: const TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          '€',
                          style: TextStyle(fontSize: 22, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: ink),
                    onPressed: () => setState(() => _large = !_large),
                    child: const Text('Change amount'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Hidden, both amounts take the same width: the template '
              '## ###,## fixes it.',
              style: TextStyle(color: Colors.black54),
            ),
          ),
          const SizedBox(height: 20),
          _row('Savings', SpoilerValue('12 480,55', controller: _balances)),
          _row('Travel fund', SpoilerValue('930,00', controller: _balances)),
          const Divider(height: 40),
          _row(
            'Login code · hold to see',
            const SpoilerValue(
              '482 913',
              effect: DecryptEffect(),
              style: TextStyle(fontFamily: 'monospace'),
              behavior: SpoilerBehavior(
                revealGesture: SpoilerRevealGesture.hold,
                autoHideAfter: Duration(seconds: 30),
              ),
            ),
          ),
          _row(
            'Wi-Fi password · tap',
            const SpoilerValue(
              'kettle-otter-19',
              effect: DecryptEffect(),
              template: '################',
              style: TextStyle(fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, Widget value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
              child: value,
            ),
          ),
        ),
      ],
    ),
  );
}
