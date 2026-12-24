import '../json/json_reader.dart';
import '../model/wire_limits.dart';

/// Where the site and its data live on Cloudflare. None of this is secret.
final class CloudflareConfig {
  CloudflareConfig._read(JsonReader r)
    : accountId = r.string('account_id', maxLength: 64),
      siteWorker = r.slug('site_worker'),
      editionWorker = r.slug('edition_worker'),
      d1DatabaseName = r.slug('d1_database_name'),
      d1DatabaseId = r.string('d1_database_id', maxLength: 64),
      compatibilityDate = r.date('compatibility_date');

  /// Account.
  final String accountId;

  /// Worker that serves the website.
  final String siteWorker;

  /// Worker that serves editions and clips.
  final String editionWorker;

  /// Database name.
  final String d1DatabaseName;

  /// Database id.
  final String d1DatabaseId;

  /// Workers runtime date.
  final String compatibilityDate;
}

/// Names and addresses from `config/site.json`.
final class SiteConfig {
  SiteConfig._(JsonReader r)
    : appName = r.string('app_name', maxLength: 30),
      appStoreName = r.string('app_store_name', maxLength: 30),
      appStoreSubtitle = r.string('app_store_subtitle', maxLength: 30),
      appStoreUrl = r.isNull('app_store_url')
          ? null
          : r.httpsUrl('app_store_url'),
      canonicalOrigin = r.httpsUrl('canonical_origin'),
      previewOrigin = r.httpsUrl('preview_origin'),
      editionFeedUrl = r.httpsUrl('edition_feed_url'),
      audioUrlPrefix = r.constant(
        'audio_url_prefix',
        WireLimits.audioUrlPrefix,
      ),
      iosBundleId = r.string('ios_bundle_id', maxLength: 80),
      editorialContact = r.string('editorial_contact', maxLength: 80),
      securityContact = r.string('security_contact', maxLength: 80),
      privacyContact = r.string('privacy_contact', maxLength: 80),
      repositoryUrl = r.httpsUrl('repository_url'),
      companionName = r.string('companion_name', maxLength: 40),
      companionUrl = r.httpsUrl('companion_url'),
      gcpProjectId = r.string('gcp_project_id', maxLength: 60),
      securityTxtExpires = r.instant('security_txt_expires'),
      cloudflare = CloudflareConfig._read(r.object('cloudflare'));

  /// Reads the config file.
  factory SiteConfig.fromJson(Object? json) {
    final r = JsonReader(json, r'$');
    final config = SiteConfig._(r);
    if (config.editionFeedUrl !=
        '${config.canonicalOrigin}/edition/v1/latest.json') {
      throw r.error('edition_feed_url', 'must sit under canonical_origin');
    }
    return config;
  }

  /// Home Screen name.
  final String appName;

  /// App Store name.
  final String appStoreName;

  /// App Store subtitle.
  final String appStoreSubtitle;

  /// The app's store page, or null until Apple has approved it.
  final String? appStoreUrl;

  /// Website origin, without a final slash.
  final String canonicalOrigin;

  /// Preview origin.
  final String previewOrigin;

  /// Address of the signed edition.
  final String editionFeedUrl;

  /// Where clips live.
  final String audioUrlPrefix;

  /// iOS bundle id.
  final String iosBundleId;

  /// Editorial mailbox.
  final String editorialContact;

  /// Security mailbox.
  final String securityContact;

  /// Privacy mailbox.
  final String privacyContact;

  /// Public repository.
  final String repositoryUrl;

  /// Sister app.
  final String companionName;

  /// Sister app's website.
  final String companionUrl;

  /// Google Cloud project, shared with the sister app by the owner's decision.
  final String gcpProjectId;

  /// When `security.txt` needs a fresh date.
  final DateTime securityTxtExpires;

  /// Cloudflare names and ids.
  final CloudflareConfig cloudflare;
}
