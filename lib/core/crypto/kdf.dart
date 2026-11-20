import 'package:cryptography/cryptography.dart';

/// Argon2id cost settings, stored in the vault header so they can change later.
class KdfParams {
  final int memoryKiB;
  final int iterations;
  final int parallelism;

  const KdfParams(this.memoryKiB, this.iterations, this.parallelism);

  /// Measured on the phone in Task 1: 1183 ms (profile build).
  static const standard = KdfParams(65536, 3, 1);

  Map<String, dynamic> toJson() => {
        'memoryKiB': memoryKiB,
        'iterations': iterations,
        'parallelism': parallelism,
      };

  factory KdfParams.fromJson(Map<String, dynamic> json) {
    int field(String name, int min, int max) {
      final v = json[name];
      if (v is! int || v < min || v > max) {
        throw FormatException('Invalid KDF parameter: $name');
      }
      return v;
    }

    final parallelism = field('parallelism', 1, 16);
    return KdfParams(
      field('memoryKiB', 8 * parallelism, 1048576),
      field('iterations', 1, 10),
      parallelism,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KdfParams &&
      other.memoryKiB == memoryKiB &&
      other.iterations == iterations &&
      other.parallelism == parallelism;

  @override
  int get hashCode => Object.hash(memoryKiB, iterations, parallelism);
}

/// Argon2id over [password] bytes with [salt]; 32-byte output.
Future<SecretKey> deriveArgon2idKey(
    List<int> password, List<int> salt, KdfParams params) {
  final argon = Argon2id(
    memory: params.memoryKiB,
    iterations: params.iterations,
    parallelism: params.parallelism,
    hashLength: 32,
  );
  return argon.deriveKey(secretKey: SecretKey(password), nonce: salt);
}
