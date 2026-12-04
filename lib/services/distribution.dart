import 'package:flutter/services.dart' show appFlavor;

/// Which channel this build is for. The Android flavor decides it:
///
///   flutter build apk --flavor direct      # APK we hand out ourselves (GitHub)
///   flutter build appbundle --flavor play  # Google Play
///
/// Google Play builds must not update themselves outside Play and should
/// only use YouTube's official Data API, so those parts are switched off.
enum Distribution { direct, play }

Distribution get distribution => appFlavor == 'play' ? Distribution.play : Distribution.direct;

bool get isPlayBuild => distribution == Distribution.play;

/// YouTube Data API key built into store builds:
///   --dart-define=YT_API_KEY=...
/// Restrict it in Google Cloud to Android app vn.family.karaoke_tv + the
/// signing certificate SHA-1 below (Play App Signing key for Play builds).
const kBuiltInApiKey = String.fromEnvironment('YT_API_KEY');

/// SHA-1 of the signing certificate, hex without colons:
///   --dart-define=YT_ANDROID_CERT=AB12...
/// Sent with API requests so an Android-restricted key accepts them.
const kAndroidCertSha1 = String.fromEnvironment('YT_ANDROID_CERT');

const kAndroidPackage = 'vn.family.karaoke_tv';

/// Public privacy policy (docs/privacy-policy.md), also entered in Play Console.
const kPrivacyPolicyUrl =
    'https://github.com/duc1205/karaoke_tv_family/blob/develop-v2/docs/privacy-policy.md';
