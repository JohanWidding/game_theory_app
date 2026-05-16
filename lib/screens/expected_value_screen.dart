import 'package:flutter/material.dart';

class ExpectedValueScreen extends StatefulWidget {
  const ExpectedValueScreen({super.key});

  @override
  State<ExpectedValueScreen> createState() => _ExpectedValueScreenState();
}

class _ExpectedValueScreenState extends State<ExpectedValueScreen> {
  int _size = 2;
  late List<List<TextEditingController>> _payoffCtrl;
  late List<TextEditingController> _rowProbCtrl;
  late List<TextEditingController> _colProbCtrl;
  String _result = '';

  @override
  void initState() {
    super.initState();
    _buildControllers(_size);
  }

  void _buildControllers(int size) {
    _payoffCtrl = List.generate(size, (_) => List.generate(size, (_) => TextEditingController(text: '0')));
    final prob = (1 / size).toStringAsFixed(size == 2 ? 2 : 3);
    _rowProbCtrl = List.generate(size, (_) => TextEditingController(text: prob));
    _colProbCtrl = List.generate(size, (_) => TextEditingController(text: prob));
  }

  void _disposeControllers() {
    for (final row in _payoffCtrl) {
      for (final c in row) {
        c.dispose();
      }
    }
    for (final c in _rowProbCtrl) {
      c.dispose();
    }
    for (final c in _colProbCtrl) {
      c.dispose();
    }
  }

  void _changeSize(int size) {
    _disposeControllers();
    setState(() {
      _size = size;
      _result = '';
      _buildControllers(size);
    });
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  void _calculate() {
    final payoffs = List.generate(_size, (i) =>
        List.generate(_size, (j) => double.tryParse(_payoffCtrl[i][j].text) ?? 0.0));
    final rowProbs = List.generate(_size, (i) => double.tryParse(_rowProbCtrl[i].text) ?? 0.0);
    final colProbs = List.generate(_size, (i) => double.tryParse(_colProbCtrl[i].text) ?? 0.0);

    final rowSum = rowProbs.fold(0.0, (a, b) => a + b);
    final colSum = colProbs.fold(0.0, (a, b) => a + b);

    if ((rowSum - 1).abs() > 0.01 || (colSum - 1).abs() > 0.01) {
      setState(() => _result =
          'Probabilities must sum to 1.\nRow sum: ${rowSum.toStringAsFixed(3)}, Col sum: ${colSum.toStringAsFixed(3)}');
      return;
    }

    double ev = 0;
    final sb = StringBuffer();
    sb.writeln('Breakdown:');
    for (int i = 0; i < _size; i++) {
      for (int j = 0; j < _size; j++) {
        final contrib = rowProbs[i] * colProbs[j] * payoffs[i][j];
        ev += contrib;
        sb.writeln(
            '  R${i + 1}×C${j + 1}: ${rowProbs[i].toStringAsFixed(3)} × ${colProbs[j].toStringAsFixed(3)} × ${payoffs[i][j]} = ${contrib.toStringAsFixed(4)}');
      }
    }
    sb.writeln();
    sb.writeln('Expected Payoff (Row player): ${ev.toStringAsFixed(4)}');

    setState(() => _result = sb.toString().trim());
  }

  Widget _compactField(TextEditingController ctrl) {
    return SizedBox(
      height: 40,
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13),
        decoration: const InputDecoration(
          isDense: true,
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        ),
      ),
    );
  }

  Widget _probField(TextEditingController ctrl) {
    return SizedBox(
      height: 40,
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13),
        decoration: const InputDecoration(
          isDense: true,
          border: OutlineInputBorder(borderSide: BorderSide(color: Colors.indigo)),
          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        ),
      ),
    );
  }

  Widget _buildGrid() {
    const colLabelStyle = TextStyle(fontWeight: FontWeight.bold, fontSize: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Column labels
        Row(children: [
          const SizedBox(width: 48),
          for (int j = 0; j < _size; j++)
            Expanded(child: Center(child: Text('C${j + 1}', style: colLabelStyle))),
          const SizedBox(width: 64, child: Center(child: Text('p(row)', style: colLabelStyle))),
        ]),
        const SizedBox(height: 4),
        for (int i = 0; i < _size; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(
                width: 48,
                child: Center(child: Text('R${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
              ),
              for (int j = 0; j < _size; j++)
                Expanded(
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: _compactField(_payoffCtrl[i][j])),
                ),
              SizedBox(
                width: 64,
                child: Padding(padding: const EdgeInsets.only(left: 6), child: _probField(_rowProbCtrl[i])),
              ),
            ]),
          ),
        const SizedBox(height: 8),
        // Col prob row
        Row(children: [
          const SizedBox(width: 48),
          for (int j = 0; j < _size; j++)
            Expanded(
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: _probField(_colProbCtrl[j])),
            ),
          const SizedBox(width: 64),
        ]),
        Row(children: [
          const SizedBox(width: 48),
          for (int j = 0; j < _size; j++)
            Expanded(child: Center(child: Text('p(col)', style: const TextStyle(fontSize: 11, color: Colors.grey)))),
          const SizedBox(width: 64),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Expected Value')),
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
            Text('Payoff Matrix & Probabilities', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Enter Row player payoffs. Set probability distributions (p rows, p cols).',
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            _buildGrid(),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _calculate, child: const Text('Calculate Expected Value')),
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
                      Text(_result, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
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
