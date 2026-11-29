/**
 * 栗子漫画 (com.hbsclj.uth) Java 层观察脚本（草稿，只打印、不改返回值）。
 *
 * 目标：
 *   (a) anythink_flutter MethodChannel：loadSplash / showSplash /
 *       loadRewardedVideo / showRewardedVideo 及回调时间线
 *   (b) 网络层：URL 含 lzsign 或 ad/reward 的请求 URL + body
 *   (c) SharedPreferences：no_ad_watch_count / no_ad_watch_date / local_no_ad_time
 *       （顺带 first_reward_no_ad_time / local_splash_ad_reward）
 *
 * 用法（本机 Frida 17.27.4 + 设备 x86_64 frida-server 17.27.4）：
 *   先确认 frida-server 已 su 拉起，应用已安装，再：
 *   frida -D 127.0.0.1:7555 -f com.hbsclj.uth -l work/frida/hook-ad.js
 * CLI 会自动注入 Java bridge。不要用裸 create_script 加载本文件。
 *
 * 限制：
 *   - Dart 层 hook 不做。主 API 若走 dart:io，OkHttp 钩子会静默，属预期。
 *   - SecShell 推迟加载真实 dex，anythink 插件类可能晚于脚本注入才出现。
 *   - 不启动、不安装：本文件仅草稿。
 */

'use strict';

var PKG = 'com.hbsclj.uth';
var CHANNEL_AT = 'anythink_sdk';
var SP_KEYS = {
  no_ad_watch_count: true,
  no_ad_watch_date: true,
  local_no_ad_time: true,
  first_reward_no_ad_time: true,
  local_splash_ad_reward: true,
  local_can_use_vip_line: true
};
var AT_METHODS = {
  initAnyThinkSDK: true,
  initSDK: true,
  loadSplash: true,
  showSplash: true,
  loadRewardedVideo: true,
  showRewardedVideo: true
};
var URL_RE = /lzsign|ad\/reward/i;
var MAX_BODY = 4096;
var RETRY_MS = 1500;
var RETRY_MAX = 40;

function ts() {
  return new Date().toISOString();
}

function log(tag, data) {
  var line = '[' + ts() + '] [' + tag + '] ' + (typeof data === 'string' ? data : JSON.stringify(data));
  console.log(line);
  try { send({ tag: tag, t: Date.now(), data: data }); } catch (e) {}
}

function trunc(s) {
  if (s === null || s === undefined) return s;
  s = '' + s;
  if (s.length > MAX_BODY) return s.substring(0, MAX_BODY) + '...(' + s.length + ')';
  return s;
}

function interestingUrl(u) {
  if (!u) return false;
  return URL_RE.test('' + u);
}

function interestingMethod(name) {
  if (!name) return false;
  if (AT_METHODS[name]) return true;
  return /splash|reward|banner|anythink|AT/i.test(name);
}

function interestingKey(k) {
  if (!k) return false;
  k = '' + k;
  if (SP_KEYS[k]) return true;
  if (k.indexOf('flutter.') === 0 && SP_KEYS[k.substring(8)]) return true;
  return /no_ad|reward|splash_ad|watch_count|watch_date/i.test(k);
}

function safeStr(obj) {
  try {
    if (obj === null || obj === undefined) return null;
    return trunc(obj.toString());
  } catch (e) {
    return '<toString ' + e + '>';
  }
}

function hookOnce(name, fn) {
  try {
    fn();
    log('HOOK-OK', name);
    return true;
  } catch (e) {
    log('HOOK-FAIL', name + ': ' + e);
    return false;
  }
}

function wrapHandler(channelName, handler) {
  if (handler === null) return handler;
  try {
    var Proxy = Java.use('java.lang.reflect.Proxy');
    var HandlerIface = Java.use('io.flutter.plugin.common.MethodChannel$MethodCallHandler');
    var InvocationHandler = Java.use('java.lang.reflect.InvocationHandler');
    var loader = handler.getClass().getClassLoader();
    var ih = Java.registerClass({
      name: 'com.hbsclj.uth.frida.McHandler_' + Math.random().toString(16).slice(2),
      implements: [InvocationHandler],
      methods: {
        invoke: function (proxy, method, args) {
          var mname = method.getName();
          if (mname === 'onMethodCall' && args && args.length >= 2) {
            try {
              var call = args[0];
              var methodName = call.method.value ? call.method.value : '' + call.method;
              var argsStr = safeStr(call.arguments);
              if (channelName === CHANNEL_AT || interestingMethod(methodName)) {
                log('AT-DART->JAVA', {
                  channel: channelName,
                  method: methodName,
                  args: argsStr
                });
              }
            } catch (e) {
              log('AT-ERR', 'onMethodCall wrap: ' + e);
            }
          }
          return method.invoke(handler, args);
        }
      }
    });
    return Proxy.newProxyInstance(loader, [HandlerIface.class], ih.$new());
  } catch (e) {
    log('AT-ERR', 'wrapHandler: ' + e);
    return handler;
  }
}

function hookMethodChannel() {
  var MethodChannel = Java.use('io.flutter.plugin.common.MethodChannel');

  MethodChannel.$init.overloads.forEach(function (ov) {
    ov.implementation = function () {
      var name = null;
      for (var i = 0; i < arguments.length; i++) {
        if (typeof arguments[i] === 'string') name = arguments[i];
      }
      var ret = ov.apply(this, arguments);
      try { this._fridaChannelName = name; } catch (e) {}
      if (name) log('MC-INIT', { channel: name });
      return ret;
    };
  });

  if (MethodChannel.setMethodCallHandler) {
    MethodChannel.setMethodCallHandler.implementation = function (handler) {
      var name = this._fridaChannelName || safeStr(this);
      if (name === CHANNEL_AT || (name && /anythink/i.test(name))) {
        log('AT-HANDLER', { channel: name, handler: handler ? handler.$className : null });
        handler = wrapHandler(name, handler);
      }
      return this.setMethodCallHandler(handler);
    };
  }

  MethodChannel.invokeMethod.overloads.forEach(function (ov) {
    ov.implementation = function () {
      var methodName = arguments[0];
      var args = arguments.length > 1 ? arguments[1] : null;
      var name = this._fridaChannelName || '';
      if (name === CHANNEL_AT || interestingMethod(methodName) || /anythink/i.test(name)) {
        log('AT-JAVA->DART', {
          channel: name,
          method: '' + methodName,
          args: safeStr(args)
        });
      }
      return ov.apply(this, arguments);
    };
  });
}

function hookFlutterJNI() {
  var JNI = Java.use('io.flutter.embedding.engine.FlutterJNI');
  if (JNI.dispatchPlatformMessage) {
    JNI.dispatchPlatformMessage.overloads.forEach(function (ov) {
      ov.implementation = function () {
        var channel = '' + arguments[0];
        if (channel === CHANNEL_AT || /anythink|shared_preferences|lzsign/i.test(channel)) {
          log('JNI-DART->JAVA', { channel: channel, argc: arguments.length });
        }
        return ov.apply(this, arguments);
      };
    });
  }
  if (JNI.handlePlatformMessageResponse) {
    /* 只作时间线锚点，不拆 ByteBuffer */
  }
}

function hookAnythinkClasses() {
  var names = [];
  Java.enumerateLoadedClasses({
    onMatch: function (c) {
      if (c.indexOf('com.anythink.flutter') === 0 || c.indexOf('com.anythink.core.api') === 0) {
        names.push(c);
      }
    },
    onComplete: function () {}
  });
  if (names.length) log('AT-CLASSES', names.slice(0, 80));

  var pluginCandidates = [
    'com.anythink.flutter.ATFlutterPlugin',
    'com.anythink.flutter.AnythinkFlutterPlugin',
    'com.anythink.flutter.AtFlutterSdkPlugin'
  ];
  pluginCandidates.forEach(function (cn) {
    try {
      var Cls = Java.use(cn);
      if (Cls.onMethodCall) {
        Cls.onMethodCall.implementation = function (call, result) {
          log('AT-PLUGIN', { cls: cn, method: '' + call.method, args: safeStr(call.arguments) });
          return this.onMethodCall(call, result);
        };
        log('HOOK-OK', cn + '.onMethodCall');
      }
    } catch (e) {}
  });
}

function hookSharedPreferences() {
  var Editor = Java.use('android.app.SharedPreferencesImpl$EditorImpl');
  function wrapPut(method, valueKey) {
    if (!Editor[method]) return;
    Editor[method].overloads.forEach(function (ov) {
      ov.implementation = function () {
        var key = '' + arguments[0];
        if (interestingKey(key)) {
          log('SP-PUT', { op: method, key: key, value: safeStr(arguments[1]) });
        }
        return ov.apply(this, arguments);
      };
    });
  }
  wrapPut('putString', 's');
  wrapPut('putInt', 'i');
  wrapPut('putLong', 'l');
  wrapPut('putBoolean', 'b');
  wrapPut('putFloat', 'f');

  if (Editor.remove) {
    Editor.remove.implementation = function (key) {
      if (interestingKey(key)) log('SP-REMOVE', { key: '' + key });
      return this.remove(key);
    };
  }
  if (Editor.apply) {
    Editor.apply.implementation = function () {
      return this.apply();
    };
  }

  try {
    var Impl = Java.use('android.app.SharedPreferencesImpl');
    Impl.getString.overload('java.lang.String', 'java.lang.String').implementation = function (k, d) {
      var v = this.getString(k, d);
      if (interestingKey(k)) log('SP-GET', { key: '' + k, value: trunc(v), def: d });
      return v;
    };
    Impl.getInt.overload('java.lang.String', 'int').implementation = function (k, d) {
      var v = this.getInt(k, d);
      if (interestingKey(k)) log('SP-GET', { key: '' + k, value: v, def: d });
      return v;
    };
    Impl.getLong.overload('java.lang.String', 'long').implementation = function (k, d) {
      var v = this.getLong(k, d);
      if (interestingKey(k)) log('SP-GET', { key: '' + k, value: '' + v, def: '' + d });
      return v;
    };
    Impl.getBoolean.overload('java.lang.String', 'boolean').implementation = function (k, d) {
      var v = this.getBoolean(k, d);
      if (interestingKey(k)) log('SP-GET', { key: '' + k, value: v, def: d });
      return v;
    };
  } catch (e) {
    log('HOOK-FAIL', 'SharedPreferencesImpl get*: ' + e);
  }
}

function hookFlutterPrefsPigeon() {
  /* Flutter 3.5 shared_preferences_android 走 pigeon 通道，最终仍落到 Android SP；
     这里再钩插件类，避免键名被加 flutter. 前缀后对不上。 */
  var candidates = [
    'io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin',
    'io.flutter.plugins.sharedpreferences.LegacySharedPreferencesPlugin'
  ];
  candidates.forEach(function (cn) {
    try {
      var Cls = Java.use(cn);
      if (Cls.onMethodCall) {
        Cls.onMethodCall.implementation = function (call, result) {
          var m = '' + call.method;
          var a = safeStr(call.arguments);
          if (/getAll|setInt|setString|setBool|remove|clear/i.test(m) || /no_ad|reward/i.test(a || '')) {
            log('SP-FLUTTER', { cls: cn, method: m, args: a });
          }
          return this.onMethodCall(call, result);
        };
        log('HOOK-OK', cn + '.onMethodCall');
      }
    } catch (e) {}
  });
}

function peekOkHttpBody(request) {
  try {
    var body = request.body();
    if (body === null) return null;
    var Buffer = Java.use('okio.Buffer');
    var buf = Buffer.$new();
    body.writeTo(buf);
    return trunc(buf.readUtf8());
  } catch (e) {
    return '<body ' + e + '>';
  }
}

function hookOkHttp() {
  var hooked = false;
  try {
    var Builder = Java.use('okhttp3.Request$Builder');
    Builder.build.implementation = function () {
      var req = this.build();
      try {
        var url = '' + req.url().toString();
        if (interestingUrl(url)) {
          log('OKHTTP-BUILD', {
            method: '' + req.method(),
            url: url,
            body: peekOkHttpBody(req)
          });
        }
      } catch (e) {}
      return req;
    };
    hooked = true;
  } catch (e) {
    log('HOOK-FAIL', 'okhttp3.Request$Builder.build: ' + e);
  }

  try {
    var RealCall = Java.use('okhttp3.internal.connection.RealCall');
    if (RealCall.execute) {
      RealCall.execute.implementation = function () {
        try {
          var url = '' + this.request().url().toString();
          if (interestingUrl(url)) {
            log('OKHTTP-EXEC', { url: url, body: peekOkHttpBody(this.request()) });
          }
        } catch (e) {}
        return this.execute();
      };
    }
    if (RealCall.enqueue) {
      RealCall.enqueue.implementation = function (cb) {
        try {
          var url = '' + this.request().url().toString();
          if (interestingUrl(url)) {
            log('OKHTTP-ASYNC', { url: url, body: peekOkHttpBody(this.request()) });
          }
        } catch (e) {}
        return this.enqueue(cb);
      };
    }
    hooked = true;
  } catch (e1) {
    try {
      var RealCall2 = Java.use('okhttp3.RealCall');
      RealCall2.execute.implementation = function () {
        try {
          var url = '' + this.request().url().toString();
          if (interestingUrl(url)) log('OKHTTP-EXEC', { url: url });
        } catch (e) {}
        return this.execute();
      };
      hooked = true;
    } catch (e2) {
      log('HOOK-FAIL', 'okhttp3 RealCall: ' + e1 + ' / ' + e2);
    }
  }

  try {
    var Chain = Java.use('okhttp3.internal.http.RealInterceptorChain');
    Chain.proceed.overload('okhttp3.Request').implementation = function (req) {
      try {
        var url = '' + req.url().toString();
        if (interestingUrl(url)) {
          log('OKHTTP-PROCEED', { url: url, method: '' + req.method(), body: peekOkHttpBody(req) });
        }
      } catch (e) {}
      return this.proceed(req);
    };
    hooked = true;
  } catch (e) {}

  return hooked;
}

function hookUrlConnection() {
  var URL = Java.use('java.net.URL');
  URL.openConnection.overload().implementation = function () {
    var u = '' + this.toString();
    var conn = this.openConnection();
    if (interestingUrl(u)) log('URL-OPEN', { url: u, conn: conn.$className });
    return conn;
  };

  try {
    var HttpURLConnection = Java.use('com.android.okhttp.internal.huc.HttpURLConnectionImpl');
    HttpURLConnection.getOutputStream.implementation = function () {
      var u = '' + this.getURL();
      if (interestingUrl(u)) log('HUC-OUT', { url: u, method: '' + this.getRequestMethod() });
      return this.getOutputStream();
    };
    HttpURLConnection.getInputStream.implementation = function () {
      var u = '' + this.getURL();
      if (interestingUrl(u)) log('HUC-IN', { url: u, code: this.getResponseCode() });
      return this.getInputStream();
    };
  } catch (e) {}

  try {
    var Inet = Java.use('java.net.InetAddress');
    Inet.getAllByName.overload('java.lang.String').implementation = function (h) {
      if (/lizi|lzsign|adnet|admod|reward/i.test(h)) log('DNS', { host: h });
      return this.getAllByName(h);
    };
  } catch (e) {}
}

function installAll() {
  hookOnce('MethodChannel', hookMethodChannel);
  hookOnce('FlutterJNI', hookFlutterJNI);
  hookOnce('anythink classes', hookAnythinkClasses);
  hookOnce('SharedPreferences', hookSharedPreferences);
  hookOnce('Flutter prefs plugin', hookFlutterPrefsPigeon);
  hookOnce('OkHttp', hookOkHttp);
  hookOnce('URLConnection/DNS', hookUrlConnection);
}

function scheduleRetry(n) {
  if (n >= RETRY_MAX) {
    log('RETRY-STOP', 'gave up finding late-loaded anythink classes');
    return;
  }
  Java.perform(function () {
    hookAnythinkClasses();
    try { hookOkHttp(); } catch (e) {}
  });
  setTimeout(function () { scheduleRetry(n + 1); }, RETRY_MS);
}

if (!Java.available) {
  console.log('[' + ts() + '] FATAL Java bridge missing. Use frida CLI 17+ so java.js is prepended.');
} else {
  Java.perform(function () {
    log('READY', { pkg: PKG, runtime: Script.runtime, java: typeof Java });
    installAll();
  });
  setTimeout(function () { scheduleRetry(0); }, RETRY_MS);
}
