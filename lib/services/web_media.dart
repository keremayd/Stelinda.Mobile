import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Uygulamayı geliştirmede tarayıcıda açmak için (Windows'ta iOS simülatörü
/// yok, 4 Ara 2026). Web'de dosya sistemi yok ve S3 tarayıcıya görselin
/// baytlarını vermiyor (CORS); görseller yerel aracıdan geçer
/// (`tool/web_dev_server.py`). Telefonda hiçbir şey değişmez.
const _mediaProxy = String.fromEnvironment('WEB_MEDIA_PROXY');

/// Web'de S3 adresini aracıdan geçirir; telefonda adres aynen kalır.
String webMediaUrl(String url) =>
    kIsWeb && _mediaProxy.isNotEmpty && url.startsWith('http')
        ? '$_mediaProxy${Uri.encodeQueryComponent(url)}'
        : url;

/// Önbellekteki kart ya da profil görseli: telefonda diskteki dosya, web'de
/// (dosya sistemi yok) aracıdan gelen adres.
ImageProvider<Object> localImage(String pathOrUrl) =>
    kIsWeb ? NetworkImage(pathOrUrl) : FileImage(File(pathOrUrl));
