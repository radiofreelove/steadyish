/// Hard limits of wire format version 1, shared with Swift through codegen.
abstract final class WireLimits {
  /// Name of the signed envelope format.
  static const envelopeFormat = 'steadyish.signed-edition';

  /// Name of the payload format.
  static const editionFormat = 'steadyish.edition';

  /// Version of both formats.
  static const version = 1;

  /// Largest decoded payload, in bytes.
  static const maxPayloadBytes = 524288;

  /// Cards allowed in one Weekly Drop.
  static const maxWeeklyDrop = 4;

  /// Where every clip must live.
  static const audioUrlPrefix = 'https://readsteadyish.com/audio/v1/';

  /// The only codec clips ship in.
  static const audioCodec = 'aac-lc-64k-mono-48k';

  /// Largest clip, in bytes.
  static const maxAudioBytes = 1500000;

  /// Longest clip, in seconds.
  static const maxAudioSeconds = 260;

  /// The number that must always be on the crisis card.
  static const crisisNumber = '988';

  /// The Cancer Support Helpline, which must also always be there.
  static const cancerHelplineNumber = '888-793-9355';
}
