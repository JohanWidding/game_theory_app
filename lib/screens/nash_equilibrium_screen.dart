import 'package:flutter/material.dart';

class NashEquilibriumScreen extends StatefulWidget {
  const NashEquilibriumScreen({super.key});

  @override
  State<NashEquilibriumScreen> createState() => _NashEquilibriumScreenState();
}

class _NashEquilibriumScreenState extends State<NashEquilibriumScreen> {
  // [row][col] controllers for each player's payoff
  final _p1 = List.generate(2, (_) => List.generate(2, (_) => TextEditingController(text: '0')));
  final _p2 = List.generate(2, (_) => List.generate(2, (_) => TextEditingController(text: '0')));
  final _isNash = [[false, false], [false, false]];
  String _result = '';

  @override
  void dispose() {
    for (final row in _p1) {
      for (final c in row) {
        c.dispose();
      }
    }
    for (final row in _p2) {
      for (final c in row) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _calculate() {
    final r = List.generate(2, (i) =>
        List.generate(2, (j) => double.tryParse(_p1[i][j].text) ?? 0.0));
    final c = List.generate(2, (i) =>
        List.generate(2, (j) => double.tryParse(_p2[i][j].text) ?? 0.0));

    final pureNE = <String>[];
    setState(() {
      for (int i = 0; i < 2; i++) {
        for (int j = 0; j < 2; j++) {
          // Pure NE: each player's choice is a best response to the other's
          _isNash[i][j] = r[i][j] >= r[1 - i][j] && c[i][j] >= c[i][1 - j];
          if (_isNash[i][j]) {
            pureNE.add('(${i == 0 ? "Up" : "Down"}, ${j == 0 ? "Left" : "Right"})');
          }
        }
      }

      final sb = StringBuffer();
      if (pureNE.isEmpty) {
        sb.writeln('No pure strategy Nash Equilibrium.');
      } else {
        sb.writeln('Pure Strategy Nash Equilibria:');
        for (final ne in pureNE) { sb.writeln('  • $ne'); }
      }

      // Mixed strategy NE for 2x2:
      // Row mixes with prob p (Up) so Col is indifferent; Col mixes with prob q (Left) so Row is indifferent.
      final d1 = c[0][0] - c[1][0] - c[0][1] + c[1][1];
      final d2 = r[0][0] - r[0][1] - r[1][0] + r[1][1];
      if (d1 != 0 && d2 != 0) {
        final p = (c[1][1] - c[1][0]) / d1;
        final q = (r[1][1] - r[0][1]) / d2;
        if (p > 0 && p < 1 && q > 0 && q < 1) {
          sb.writeln('\nMixed Strategy Nash Equilibrium:');
          sb.writeln('  Row: Up with p = ${p.toStringAsFixed(3)}, Down with ${(1 - p).toStringAsFixed(3)}');
          sb.writeln('  Col: Left with q = ${q.toStringAsFixed(3)}, Right with ${(1 - q).toStringAsFixed(3)}');
        }
      }
      _result = sb.toString().trim();
    });
  }

  Widget _payoffField(TextEditingController ctrl, String label) {
    return SizedBox(
      width: 68,
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        ),
      ),
    );
  }

  Widget _payoffCell(int row, int col) {
    final isNE = _isNash[row][col];
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        border: Border.all(color: isNE ? Colors.green : Colors.grey.shade300, width: isNE ? 2 : 1),
        color: isNE ? Colors.green.shade50 : null,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _payoffField(_p1[row][col], 'P1'),
          const SizedBox(height: 6),
          _payoffField(_p2[row][col], 'P2'),
          if (isNE)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('★ NE',
                  style: TextStyle(color: Colors.green, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const bold = TextStyle(fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: const Text('Nash Equilibrium')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('2×2 Strategic Form Game', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Enter payoffs for Row player (P1) and Column player (P2) in each cell.',
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 20),
            Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {
                0: FixedColumnWidth(72),
                1: FlexColumnWidth(),
                2: FlexColumnWidth(),
              },
              children: [
                TableRow(
                  decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest),
                  children: [
                    const SizedBox(height: 40),
                    const Center(child: Padding(padding: EdgeInsets.all(8), child: Text('Left', style: bold))),
                    const Center(child: Padding(padding: EdgeInsets.all(8), child: Text('Right', style: bold))),
                  ],
                ),
                for (int i = 0; i < 2; i++)
                  TableRow(children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Center(child: Text(i == 0 ? 'Up' : 'Down', style: bold)),
                    ),
                    Padding(padding: const EdgeInsets.all(6), child: _payoffCell(i, 0)),
                    Padding(padding: const EdgeInsets.all(6), child: _payoffCell(i, 1)),
                  ]),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _calculate,
                child: const Text('Find Nash Equilibria'),
              ),
            ),
            if (_result.isNotEmpty) ...[
              const SizedBox(height: 20),
              Card(
                color: theme.colorScheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Results', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Text(_result),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
