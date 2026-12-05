import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

/// 进 App 拉一次文学句子。诗词优先，失败再走文学一言，再失败从本地库随机。
class LiteratureQuote {
  const LiteratureQuote({required this.text, required this.credit});

  final String text;
  final String credit;

  static final _rng = math.Random();

  static const fallback = LiteratureQuote(
    text: '山回路转不见君，雪上空留马行处。',
    credit: '岑参 · 白雪歌送武判官归京',
  );

  /// 本地短句，避免接口总回同一首。
  static const local = <LiteratureQuote>[
    LiteratureQuote(text: '山回路转不见君，雪上空留马行处。', credit: '岑参 · 白雪歌送武判官归京'),
    LiteratureQuote(text: '欲买桂花同载酒，终不似，少年游。', credit: '刘过 · 唐多令'),
    LiteratureQuote(text: '人生若只如初见，何事秋风悲画扇。', credit: '纳兰性德 · 木兰词'),
    LiteratureQuote(text: '我寄愁心与明月，随君直到夜郎西。', credit: '李白 · 闻王昌龄左迁龙标遥有此寄'),
    LiteratureQuote(text: '疏影横斜水清浅，暗香浮动月黄昏。', credit: '林逋 · 山园小梅'),
    LiteratureQuote(text: '落花人独立，微雨燕双飞。', credit: '晏几道 · 临江仙'),
    LiteratureQuote(text: '夜阑卧听风吹雨，铁马冰河入梦来。', credit: '陆游 · 十一月四日风雨大作'),
    LiteratureQuote(text: '春风又绿江南岸，明月何时照我还。', credit: '王安石 · 泊船瓜洲'),
    LiteratureQuote(text: '问渠那得清如许，为有源头活水来。', credit: '朱熹 · 观书有感'),
    LiteratureQuote(text: '不畏浮云遮望眼，自缘身在最高层。', credit: '王安石 · 登飞来峰'),
    LiteratureQuote(text: '纸上得来终觉浅，绝知此事要躬行。', credit: '陆游 · 冬夜读书示子聿'),
    LiteratureQuote(text: '会当凌绝顶，一览众山小。', credit: '杜甫 · 望岳'),
    LiteratureQuote(text: '沉舟侧畔千帆过，病树前头万木春。', credit: '刘禹锡 · 酬乐天扬州初逢席上见赠'),
    LiteratureQuote(text: '长风破浪会有时，直挂云帆济沧海。', credit: '李白 · 行路难'),
    LiteratureQuote(text: '采菊东篱下，悠然见南山。', credit: '陶渊明 · 饮酒'),
    LiteratureQuote(text: '明月松间照，清泉石上流。', credit: '王维 · 山居秋暝'),
    LiteratureQuote(text: '孤舟蓑笠翁，独钓寒江雪。', credit: '柳宗元 · 江雪'),
    LiteratureQuote(text: '莫愁前路无知己，天下谁人不识君。', credit: '高适 · 别董大'),
    LiteratureQuote(text: '海内存知己，天涯若比邻。', credit: '王勃 · 送杜少府之任蜀州'),
    LiteratureQuote(text: '洛阳亲友如相问，一片冰心在玉壶。', credit: '王昌龄 · 芙蓉楼送辛渐'),
    LiteratureQuote(text: '停车坐爱枫林晚，霜叶红于二月花。', credit: '杜牧 · 山行'),
    LiteratureQuote(text: '春色满园关不住，一枝红杏出墙来。', credit: '叶绍翁 · 游园不值'),
    LiteratureQuote(text: '小荷才露尖尖角，早有蜻蜓立上头。', credit: '杨万里 · 小池'),
    LiteratureQuote(text: '接天莲叶无穷碧，映日荷花别样红。', credit: '杨万里 · 晓出净慈寺送林子方'),
    LiteratureQuote(text: '竹外桃花三两枝，春江水暖鸭先知。', credit: '苏轼 · 惠崇春江晚景'),
    LiteratureQuote(text: '但愿人长久，千里共婵娟。', credit: '苏轼 · 水调歌头'),
    LiteratureQuote(text: '枝上柳绵吹又少，天涯何处无芳草。', credit: '苏轼 · 蝶恋花'),
    LiteratureQuote(text: '众里寻他千百度，蓦然回首，那人却在灯火阑珊处。', credit: '辛弃疾 · 青玉案'),
    LiteratureQuote(text: '稻花香里说丰年，听取蛙声一片。', credit: '辛弃疾 · 西江月'),
    LiteratureQuote(text: '大漠孤烟直，长河落日圆。', credit: '王维 · 使至塞上'),
  ];

  static LiteratureQuote randomLocal() => local[_rng.nextInt(local.length)];

  static Future<LiteratureQuote> fetch() async {
    final http = HttpClient();
    try {
      final remote = await _jinrishici(http) ?? await _hitokoto(http);
      if (remote != null) return remote;
      return randomLocal();
    } catch (_) {
      return randomLocal();
    } finally {
      http.close(force: true);
    }
  }

  static Future<LiteratureQuote?> _jinrishici(HttpClient http) async {
    try {
      final req = await http.getUrl(Uri.parse('https://v2.jinrishici.com/one.json'));
      req.headers.set(HttpHeaders.userAgentHeader, 'lizi-helper/1.0');
      // 去掉默认缓存头，避免总是同一句。
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final raw = jsonDecode(await res.transform(utf8.decoder).join());
      if (raw is! Map) return null;
      final data = raw['data'];
      if (data is! Map) return null;
      final content = '${data['content'] ?? ''}'.trim();
      if (content.isEmpty) return null;
      final origin = data['origin'];
      var credit = '今日诗词';
      if (origin is Map) {
        final author = '${origin['author'] ?? ''}'.trim();
        final title = '${origin['title'] ?? ''}'.trim();
        credit = [
          if (author.isNotEmpty) author,
          if (title.isNotEmpty) title,
        ].join(' · ');
        if (credit.isEmpty) credit = '今日诗词';
      }
      return LiteratureQuote(text: content, credit: credit);
    } catch (_) {
      return null;
    }
  }

  static Future<LiteratureQuote?> _hitokoto(HttpClient http) async {
    try {
      final req = await http.getUrl(
        Uri.parse('https://v1.hitokoto.cn/?c=i&c=d&encode=json'),
      );
      req.headers.set(HttpHeaders.userAgentHeader, 'lizi-helper/1.0');
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final raw = jsonDecode(await res.transform(utf8.decoder).join());
      if (raw is! Map) return null;
      final text = '${raw['hitokoto'] ?? ''}'.trim();
      if (text.isEmpty) return null;
      final from = '${raw['from'] ?? ''}'.trim();
      final who = '${raw['from_who'] ?? ''}'.trim();
      final credit = [
        if (who.isNotEmpty) who,
        if (from.isNotEmpty) from,
      ].join(' · ');
      return LiteratureQuote(
        text: text,
        credit: credit.isEmpty ? '一言' : credit,
      );
    } catch (_) {
      return null;
    }
  }
}
