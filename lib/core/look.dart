/// شكل التطبيق اللي اختاره المستخدم.
enum LookColor { blue, teal, green, apricot, rose, violet, grey, night }

enum LookShape { glow, gradient, waves, photo }

enum LookCard { glass, solid, outline }

/// مربع الحركات: كارت لكل حركة، أو كارت واحد لحركات اليوم كله.
enum LookTx { each, day }

class Look {
  const Look({
    this.color = LookColor.blue,
    this.shape = LookShape.glow,
    this.card = LookCard.glass,
    this.tx = LookTx.each,
  });

  final LookColor color;
  final LookShape shape;
  final LookCard card;
  final LookTx tx;

  /// "ليل" داكن دايماً، مهما كان اختيار فاتح أو داكن.
  bool get alwaysDark => color == LookColor.night;

  /// قيمة مش معروفة (نسخة احتياطية من إصدار أحدث) بترجع للأساسي.
  factory Look.fromMap(Map<String, Object?> m) => Look(
        color: LookColor.values.asNameMap()[m['look_color']] ?? LookColor.blue,
        shape: LookShape.values.asNameMap()[m['look_shape']] ?? LookShape.glow,
        card: LookCard.values.asNameMap()[m['look_card']] ?? LookCard.glass,
        tx: LookTx.values.asNameMap()[m['look_tx']] ?? LookTx.each,
      );

  Map<String, Object?> toMap() =>
      {'look_color': color.name, 'look_shape': shape.name, 'look_card': card.name, 'look_tx': tx.name};

  Look copyWith({LookColor? color, LookShape? shape, LookCard? card, LookTx? tx}) =>
      Look(color: color ?? this.color, shape: shape ?? this.shape, card: card ?? this.card, tx: tx ?? this.tx);

  @override
  bool operator ==(Object other) =>
      other is Look && other.color == color && other.shape == shape && other.card == card && other.tx == tx;

  @override
  int get hashCode => Object.hash(color, shape, card, tx);
}
