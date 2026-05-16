import 'package:flutter/material.dart';

class ZeroSumScreen extends StatefulWidget {
  const ZeroSumScreen({super.key});

  @override
  State<ZeroSumScreen> createState() => _ZeroSumScreenState();
}

class _ZeroSumScreenState extends State<ZeroSumScreen> {
  int _size = 2;
  late List<List<TextEditingController>> _ctrl;
  String _result = '';
  // Highlight indices
  int _maximinRow = -1;
  int _minimaxCol = -1;
  bool _hasSaddle = false;

  @override
  void initState() {
    super.initState();
    _buildControllers(_size);
  }

  void _buildControllers(int size) {
    _ctrl = List.generate(size, (_) => List.generate(size, (_) => TextEditingController(text: '0')));
  }

  void _disposeControllers() {
    for (final row in _ctrl) {
      for (final c in row) {
        c.dispose();
      }
    }
  }

  void _changeSize(int size) {
    _disposeControllers();
    setState(() {
      _size = size;
      _result = '';
      _maximinRow = -1;
      _minimaxCol = -1;
      _hasSaddle = false;
      _buildControllers(size);
    });
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  void _calculate() {
    final v = List.generate(_size, (i) =>
        List.generate(_size, (j) => double.tryParse(_ctrl[i][j].text) ?? 0.0));

    // Row minimums (worst case for row player in each row)
    final rowMins = List.generate(_size, (i) => v[i].reduce((a, b) => a < b ? a : b));

    // Col maximums (worst case for col player in each col)
    final colMaxs = List.generate(_size, (j) =>
        List.generate(_size, (i) => v[i][j]).reduce((a, b) => a > b ? a : b));

    // Maximin: row player's best guaranteed payoff
    final maximin = rowMins.reduce((a, b) => a > b ? a : b);
    final maximinRow = rowMins.indexOf(maximin);

    // Minimax: col player's best guaranteed outcome (min from row player's view)
    final minimax = colMaxs.reduce((a, b) => a < b ? a : b);
    final minimaxCol = colMaxs.indexOf(minimax);

    final hasSaddle = (maximin - minimax).abs() < 1e-9;

    final sb = StringBuffer();
    sb.writeln('Row minimums: ${rowMins.map((x) => x.toStringAsFixed(2)).join(', ')}');
    sb.writeln('Col maximums: ${colMaxs.map((x) => x.toStringAsFixed(2)).join(', ')}');
    sb.writeln();
    sb.writeln('Maximin (Row player strategy): Row ${maximinRow + 1}');
    sb.writeln('  Guarantees at least: ${maximin.toStringAsFixed(2)}');
    sb.writeln();
    sb.writeln('Minimax (Col player strategy): Col ${minimaxCol + 1}');
    sb.writeln('  Limits row player to at most: ${minimax.toStringAsFixed(2)}');
    sb.writeln();
    if (hasSaddle) {
      sb.writeln('✓ Saddle Point at (R${maximinRow + 1}, C${minimaxCol + 1})');
      sb.writeln('  Game value = ${maximin.toStringAsFixed(2)}');
      sb.writeln('  Pure strategy equilibrium exists.');
    } else {
      sb.writeln('✗ No Saddle Point (maximin ≠ minimax)');
      sb.writeln('  Mixed strategies are required for equilibrium.');
    }

    setState(() {
      _result = sb.toString().trim();
      _maximinRow = maximinRow;
      _minimaxCol = minimaxCol;
      _hasSaddle = hasSaddle;
    });
  }

  Color? _cellColor(int i, int j) {
    if (_hasSaddle && i == _maximinRow && j == _minimaxCol) return Colors.green.shade100;
    if (!_hasSaddle && i == _maximinRow) return Colors.blue.shade50;
    if (!_hasSaddle && j == _minimaxCol) return Colors.orange.shade50;
    return null;
  }

  Widget _buildGrid() {
    const labelStyle = TextStyle(fontWeight: FontWeight.bold, fontSize: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          const SizedBox(width: 48),
          for (int j = 0; j < _size; j++)
            Expanded(child: Center(child: Text('C${j + 1}', style: labelStyle))),
        ]),
        const SizedBox(height: 4),
        for (int i = 0; i < _size; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(width: 48, child: Center(child: Text('R${i + 1}', style: labelStyle))),
              for (int j = 0; j < _size; j++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Container(
                      decoration: BoxDecoration(
                        color: _cellColor(i, j),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: SizedBox(
                        height: 44,
                        child: TextField(
                          controller: _ctrl[i][j],
                          keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14),
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Zero-Sum / Minimax')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Matrix Size', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 2, label: Text('2×2')),
                ButtonSegment(value: 3, label: Text('3×3')),
              ],
              selected: {_size},
              onSelectionChanged: (s) => _changeSize(s.first),
            ),
            const SizedBox(height: 20),
            Text('Row Player Payoffs', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Col player receives the negative of each value (zero-sum).',
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            _buildGrid(),
            if (_result.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(children: [
                _legend(Colors.blue.shade50, 'Maximin row'),
                const SizedBox(width: 12),
                _legend(Colors.orange.shade50, 'Minimax col'),
                const SizedBox(width: 12),
                _legend(Colors.green.shade100, 'Saddle point'),
              ]),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _calculate, child: const Text('Find Minimax Strategy')),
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

  Widget _legend(Color color, String label) {
    return Row(children: [
      Container(width: 14, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
    ]);
  }
}
