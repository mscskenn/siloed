/// The three text sizes the user can pick (Task 21 adds the setting).
/// No Flutter import, so the domain layer can use it.
enum TextSizeChoice {
  normal(1.0),
  large(1.15),
  extraLarge(1.3);

  const TextSizeChoice(this.scale);

  final double scale;
}
