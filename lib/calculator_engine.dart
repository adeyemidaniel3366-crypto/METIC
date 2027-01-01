import 'dart:math' as math;

/// Standard expression-based calculator engine (Google Calculator / iOS
/// behaviour): the full expression accumulates and is evaluated with
/// operator precedence, instead of collapsing to one pending operation.
///
/// Canonical expression syntax (what the UI stores):
///   numbers      12  3.14  .5  1e15 (only from recalled results)
///   constants    π  e  φ  τ
///   binary       +  -  ×  ÷  ^  ʸ√  nPr  nCr  mod
///   functions    sin( cos( tan( asin( acos( atan( sinh( cosh( tanh(
///                log( ln( log2( log10( exp( expm1( abs( round( floor(
///                ceil( √( ∛(
///   postfix      ²  ³  !  %
///   parentheses  ( )
///
/// Precedence, tightest first: postfix, power/root/combinatorics
/// (right-associative), unary minus, × ÷ mod + implicit multiplication,
/// then + −. Percent is contextual in addition/subtraction
/// (200+10% = 220) and plain /100 elsewhere (200×10% = 20, 50% = 0.5).
class CalculatorEngine {
  CalculatorEngine({this.degrees = true});

  /// Trig input/output in degrees when true, radians when false.
  bool degrees;

  /// Evaluate [expression]. Throws [FormatException] on malformed input
  /// or a domain error (divide by zero, √ of negative, log of ≤ 0, …);
  /// callers show "Error". Non-finite results also throw.
  double evaluate(String expression) {
    final parser = _Parser(_tokenize(expression), degrees);
    final value = parser.parseExpression();
    parser.expectEnd();
    if (!value.isFinite) {
      throw const FormatException('Non-finite result');
    }
    return value;
  }

  /// Live preview while typing: auto-closes open parentheses and drops
  /// trailing operators, so "2×2+" previews 4 and "2×2+4" previews 8.
  /// Returns null when there is nothing meaningful to preview yet
  /// (empty, a lone number, or an incomplete function call).
  double? preview(String expression) {
    var expr = expression.trim();
    if (expr.isEmpty) return null;
    // Nothing to preview for a single plain number/constant.
    if (RegExp(r'^-?[\d.]+$').hasMatch(expr) ||
        const {'π', 'e', 'φ', 'τ'}.contains(expr)) {
      return null;
    }
    // Drop trailing binary operators / open parens / function opens.
    while (expr.isNotEmpty &&
        (expr.endsWith('+') ||
            expr.endsWith('-') ||
            expr.endsWith('×') ||
            expr.endsWith('÷') ||
            expr.endsWith('^') ||
            expr.endsWith('(') ||
            expr.endsWith('ʸ√') ||
            expr.endsWith('nPr') ||
            expr.endsWith('nCr') ||
            expr.endsWith('mod'))) {
      expr = expr.substring(0, expr.length - 1).trimRight();
      // A function name left dangling after its '(' was dropped.
      final dangling = RegExp(
        r'(sin|cos|tan|asin|acos|atan|sinh|cosh|tanh|log2|log10|log|ln|exp|expm1|abs|round|floor|ceil|√|∛)$',
      );
      expr = expr.replaceAll(dangling, '').trimRight();
    }
    if (expr.isEmpty) return null;
    final open = '('.allMatches(expr).length;
    final close = ')'.allMatches(expr).length;
    if (open > close) expr = expr + ')' * (open - close);
    try {
      return evaluate(expr);
    } on FormatException {
      return null;
    }
  }

  /// Whether [expression] is complete enough for '=' to act on
  /// (non-empty, not ending in an operator/open paren, balanced enough
  /// that auto-closing is only a convenience).
  bool isComplete(String expression) {
    final expr = expression.trim();
    if (expr.isEmpty) return false;
    if (RegExp(r'[+\-×÷^(]$').hasMatch(expr) ||
        expr.endsWith('ʸ√') ||
        expr.endsWith('nPr') ||
        expr.endsWith('nCr') ||
        expr.endsWith('mod')) {
      return false;
    }
    return preview(expr) != null ||
        RegExp(r'^-?[\d.]+$').hasMatch(expr) == false &&
            _tryEvaluate(expr) != null;
  }

  double? _tryEvaluate(String expr) {
    final open = '('.allMatches(expr).length;
    final close = ')'.allMatches(expr).length;
    final closed = open > close ? expr + ')' * (open - close) : expr;
    try {
      return evaluate(closed);
    } on FormatException {
      return null;
    }
  }

  /// Auto-close open parentheses (used when '=' is pressed).
  String closeParentheses(String expression) {
    final open = '('.allMatches(expression).length;
    final close = ')'.allMatches(expression).length;
    return open > close ? expression + ')' * (open - close) : expression;
  }
}

// ────────────────────────────────────────────────────────────────────
// Tokenizer
// ────────────────────────────────────────────────────────────────────

enum _TokKind { number, constant, op, function, lParen, rParen, postfix }

class _Tok {
  const _Tok(this.kind, this.text, [this.value]);
  final _TokKind kind;
  final String text;
  final double? value;
}

const _functions = [
  'sinh',
  'cosh',
  'tanh',
  'asin',
  'acos',
  'atan',
  'sin',
  'cos',
  'tan',
  'log10',
  'log2',
  'log',
  'ln',
  'expm1',
  'exp',
  'abs',
  'round',
  'floor',
  'ceil',
];

List<_Tok> _tokenize(String input) {
  final tokens = <_Tok>[];
  var i = 0;
  while (i < input.length) {
    final ch = input[i];
    if (ch == ' ') {
      i++;
      continue;
    }
    // Numbers, including scientific notation from recalled results.
    if (RegExp(r'[0-9.]').hasMatch(ch)) {
      final match = RegExp(
        r'(\d+\.?\d*|\.\d+)(e[+-]?\d+)?',
      ).matchAsPrefix(input, i);
      if (match == null) throw const FormatException('Bad number');
      final text = match.group(0)!;
      tokens.add(_Tok(_TokKind.number, text, double.parse(text)));
      i += text.length;
      continue;
    }
    // Multi-character operators first.
    var matched = false;
    for (final op in const ['nPr', 'nCr', 'mod', 'ʸ√']) {
      if (input.startsWith(op, i)) {
        tokens.add(_Tok(_TokKind.op, op));
        i += op.length;
        matched = true;
        break;
      }
    }
    if (matched) continue;
    // Functions (must be followed by '(' in canonical form).
    for (final fn in _functions) {
      if (input.startsWith(fn, i)) {
        tokens.add(_Tok(_TokKind.function, fn));
        i += fn.length;
        matched = true;
        break;
      }
    }
    if (matched) continue;
    switch (ch) {
      case 'π':
        tokens.add(_Tok(_TokKind.constant, ch, math.pi));
      case 'e':
        tokens.add(_Tok(_TokKind.constant, ch, math.e));
      case 'φ':
        tokens.add(_Tok(_TokKind.constant, ch, (1 + math.sqrt(5)) / 2));
      case 'τ':
        tokens.add(_Tok(_TokKind.constant, ch, 2 * math.pi));
      case '(':
        tokens.add(const _Tok(_TokKind.lParen, '('));
      case ')':
        tokens.add(const _Tok(_TokKind.rParen, ')'));
      case '√':
      case '∛':
        tokens.add(_Tok(_TokKind.function, ch));
      case '²':
      case '³':
      case '!':
      case '%':
        tokens.add(_Tok(_TokKind.postfix, ch));
      case '+':
      case '-':
      case '×':
      case '÷':
      case '^':
        tokens.add(_Tok(_TokKind.op, ch));
      default:
        throw FormatException('Unexpected character: $ch');
    }
    i++;
  }
  return tokens;
}

// ────────────────────────────────────────────────────────────────────
// Recursive-descent parser/evaluator
// ────────────────────────────────────────────────────────────────────

class _Parser {
  _Parser(this.tokens, this.degrees);

  final List<_Tok> tokens;
  final bool degrees;
  int _pos = 0;

  _Tok? get _peek => _pos < tokens.length ? tokens[_pos] : null;
  _Tok _next() => tokens[_pos++];

  void expectEnd() {
    if (_pos != tokens.length) {
      throw const FormatException('Trailing input');
    }
  }

  bool _isOp(String op) => _peek?.kind == _TokKind.op && _peek!.text == op;

  /// expression := term (('+' | '-') term)*
  /// Percent on the right of +/− is contextual: 200+10% = 200+20.
  double parseExpression() {
    var value = _parseTerm();
    while (_isOp('+') || _isOp('-')) {
      final op = _next().text;
      final rhs = _parseTermNode();
      final rhsValue = rhs.isPercent ? value * rhs.rawValue / 100 : rhs.value;
      value = op == '+' ? value + rhsValue : value - rhsValue;
    }
    return value;
  }

  double _parseTerm() => _parseTermNode().value;

  /// term := factor (('×' | '÷' | 'mod' | implicit) factor)*
  _Node _parseTermNode() {
    var node = _parseFactor();
    while (true) {
      if (_isOp('×') || _isOp('÷') || _isOp('mod')) {
        final op = _next().text;
        final rhs = _parseFactor().value;
        node = _Node(switch (op) {
          '×' => node.value * rhs,
          '÷' =>
            rhs == 0
                ? throw const FormatException('Divide by zero')
                : node.value / rhs,
          _ =>
            rhs == 0
                ? throw const FormatException('Divide by zero')
                : node.value % rhs,
        });
      } else if (_startsPrimary(_peek)) {
        // Implicit multiplication: 2π, 3(4+1), )( , 2sin(30)
        node = _Node(node.value * _parseFactor().value);
      } else {
        break;
      }
    }
    return node;
  }

  bool _startsPrimary(_Tok? tok) =>
      tok != null &&
      (tok.kind == _TokKind.number ||
          tok.kind == _TokKind.constant ||
          tok.kind == _TokKind.function ||
          tok.kind == _TokKind.lParen);

  /// factor := unary (('^' | 'ʸ√' | 'nPr' | 'nCr') factor)?  (right-assoc)
  _Node _parseFactor() {
    // Power binds tighter than unary minus: -2^2 = -(2^2) = -4,
    // while the exponent itself may be negative: 2^-2 = 0.25.
    if (_isOp('-')) {
      _next();
      return _Node(-_parseFactor().value);
    }
    if (_isOp('+')) {
      _next();
      return _parseFactor();
    }
    final base = _parseUnary();
    if (_isOp('^') || _isOp('ʸ√') || _isOp('nPr') || _isOp('nCr')) {
      final op = _next().text;
      final exponent = _parseFactor().value;
      return _Node(switch (op) {
        '^' => _pow(base.value, exponent),
        'ʸ√' => _root(base.value, exponent),
        'nPr' => _nPr(base.value, exponent),
        _ => _nCr(base.value, exponent),
      });
    }
    return base;
  }

  /// unary := ('-' | '+') unary | postfix
  _Node _parseUnary() {
    if (_isOp('-')) {
      _next();
      return _Node(-_parseUnary().value);
    }
    if (_isOp('+')) {
      _next();
      return _parseUnary();
    }
    return _parsePostfix();
  }

  /// postfix := primary ('²' | '³' | '!' | '%')*
  /// A trailing % marks the node as percent (value kept unscaled so
  /// addition can apply it contextually; elsewhere it scales by /100
  /// when the node is consumed as a plain value — see _Node.value).
  _Node _parsePostfix() {
    var node = _Node(_parsePrimary());
    while (_peek?.kind == _TokKind.postfix) {
      final op = _next().text;
      node = switch (op) {
        '²' => _Node(node.value * node.value),
        '³' => _Node(node.value * node.value * node.value),
        '!' => _Node(_factorial(node.value)),
        '%' => _Node.percent(node.rawValue),
        _ => node,
      };
    }
    return node;
  }

  double _parsePrimary() {
    final tok = _peek;
    if (tok == null) throw const FormatException('Unexpected end');
    switch (tok.kind) {
      case _TokKind.number:
      case _TokKind.constant:
        _next();
        return tok.value!;
      case _TokKind.lParen:
        _next();
        final value = parseExpression();
        if (_peek?.kind != _TokKind.rParen) {
          throw const FormatException('Missing )');
        }
        _next();
        return value;
      case _TokKind.function:
        _next();
        if (_peek?.kind != _TokKind.lParen) {
          throw FormatException('${tok.text} needs (');
        }
        _next();
        final arg = parseExpression();
        if (_peek?.kind != _TokKind.rParen) {
          throw const FormatException('Missing )');
        }
        _next();
        return _applyFunction(tok.text, arg);
      default:
        throw FormatException('Unexpected ${tok.text}');
    }
  }

  double _applyFunction(String fn, double x) {
    final toRad = degrees ? math.pi / 180 : 1.0;
    final fromRad = degrees ? 180 / math.pi : 1.0;
    final result = switch (fn) {
      'sin' => math.sin(x * toRad),
      'cos' => math.cos(x * toRad),
      'tan' => _tan(x),
      'asin' =>
        (x >= -1 && x <= 1)
            ? math.asin(x) * fromRad
            : throw const FormatException('asin domain'),
      'acos' =>
        (x >= -1 && x <= 1)
            ? math.acos(x) * fromRad
            : throw const FormatException('acos domain'),
      'atan' => math.atan(x) * fromRad,
      'sinh' => _sinh(x),
      'cosh' => _cosh(x),
      'tanh' => _tanh(x),
      'log' || 'log10' =>
        x > 0
            ? math.log(x) / math.ln10
            : throw const FormatException('log domain'),
      'ln' => x > 0 ? math.log(x) : throw const FormatException('ln domain'),
      'log2' =>
        x > 0
            ? math.log(x) / math.ln2
            : throw const FormatException('log domain'),
      'exp' => math.exp(x),
      'expm1' => math.exp(x) - 1,
      'abs' => x.abs(),
      'round' => x.roundToDouble(),
      'floor' => x.floorToDouble(),
      'ceil' => x.ceilToDouble(),
      '√' => x >= 0 ? math.sqrt(x) : throw const FormatException('√ domain'),
      '∛' =>
        x >= 0
            ? math.pow(x, 1 / 3).toDouble()
            : -math.pow(-x, 1 / 3).toDouble(),
      _ => throw FormatException('Unknown function $fn'),
    };
    if (!result.isFinite) throw const FormatException('Non-finite result');
    return result;
  }

  double _tan(double x) {
    if (degrees) {
      // tan(90°), tan(270°), … are undefined, not huge numbers.
      final mod = ((x % 180) + 180) % 180;
      if ((mod - 90).abs() < 1e-12) {
        throw const FormatException('tan undefined');
      }
      return math.tan(x * math.pi / 180);
    }
    return math.tan(x);
  }
}

/// A parsed value; percent nodes keep the raw percentage so addition
/// can apply them contextually. [value] is the plain numeric value
/// (percent already scaled by /100).
class _Node {
  _Node(this._value) : isPercent = false;
  _Node.percent(this._value) : isPercent = true;

  final double _value;
  final bool isPercent;

  double get rawValue => _value;
  double get value => isPercent ? _value / 100 : _value;
}

double _pow(double base, double exponent) {
  final result = math.pow(base, exponent).toDouble();
  if (result.isNaN) throw const FormatException('Power domain');
  return result;
}

/// a ʸ√ b = b-th root of a (existing METIC button order).
double _root(double a, double b) {
  if (b == 0) throw const FormatException('Root domain');
  if (a < 0) {
    final oddIntegerRoot = b == b.roundToDouble() && b.toInt().isOdd;
    if (!oddIntegerRoot) throw const FormatException('Root domain');
    return -math.pow(-a, 1 / b).toDouble();
  }
  return math.pow(a, 1 / b).toDouble();
}

double _factorial(double x) {
  if (x < 0 || x != x.floorToDouble() || x > 170) {
    throw const FormatException('Factorial domain');
  }
  var result = 1.0;
  for (var i = 2; i <= x.toInt(); i++) {
    result *= i;
  }
  return result;
}

double _nPr(double a, double b) {
  _checkCombinatorics(a, b);
  var result = 1.0;
  for (var i = 0; i < b.toInt(); i++) {
    result *= a.toInt() - i;
    if (!result.isFinite) throw const FormatException('Overflow');
  }
  return result;
}

double _nCr(double a, double b) {
  _checkCombinatorics(a, b);
  var n = a.toInt();
  var r = b.toInt();
  if (r > n - r) r = n - r;
  var result = 1.0;
  for (var i = 1; i <= r; i++) {
    result = result * (n - r + i) / i;
    if (!result.isFinite) throw const FormatException('Overflow');
  }
  return result;
}

void _checkCombinatorics(double a, double b) {
  if (a != a.roundToDouble() ||
      b != b.roundToDouble() ||
      a < 0 ||
      b < 0 ||
      b > a ||
      a > 10000) {
    throw const FormatException('Combinatorics domain');
  }
}

double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
double _tanh(double x) {
  if (x > 20) return 1;
  if (x < -20) return -1;
  final e2x = math.exp(2 * x);
  return (e2x - 1) / (e2x + 1);
}
