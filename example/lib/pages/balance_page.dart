import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// A banking home screen: balances that roll in like an odometer and
/// hide their length, an eye button that hides them all at once, and a
/// login code and a password that decrypt into place, and a savings card
/// under fluted glass. Sample values.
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
    // Refraction from the first frame instead of the blur fallback.
    FlutedGlass.precache();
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
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: SpoilerOverlay(
              config: WidgetSpoilerConfig.flutedGlass(),
              child: const _SavingsCard(),
            ),
          ),
          const SizedBox(height: 8),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Fluted glass: the card shows through as shapes. Tap to reveal.',
              style: TextStyle(color: Colors.black54),
            ),
          ),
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
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: DefaultTextStyle.merge(
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                ),
                child: value,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _SavingsCard extends StatelessWidget {
  const _SavingsCard();

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFFFFF7EE);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE0723C), Color(0xFF8E2F5A)],
        ),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: ink),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.beach_access_outlined, color: ink),
                SizedBox(width: 10),
                Text(
                  'Holiday fund',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '2 340,00 € of 4 000 €',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: const LinearProgressIndicator(
                value: 0.585,
                minHeight: 8,
                color: ink,
                backgroundColor: Color(0x40FFFFFF),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Goal: 12 July · 58%',
              style: TextStyle(fontSize: 13, color: Color(0xCCFFF7EE)),
            ),
          ],
        ),
      ),
    );
  }
}
