extends Node

signal search_complete(title, context)
signal random_complete(title, context)
signal wikitext_complete(titles, context)
signal wikitext_failed(titles, message)
signal wikidata_complete(ids, context)
signal images_complete(files, context)
signal commons_images_complete(category, context)

const MAX_BATCH_SIZE = 50
const REQUEST_DELAY_MS = 1000

# TODO: wikimedia support, and category support
const WIKIMEDIA_COMMONS_PREFIX = "https://commons.wikimedia.org/wiki/"
const WIKIDATA_PREFIX = "https://www.wikidata.org/wiki/"

const WIKIDATA_COMMONS_CATEGORY = "P373"
const WIKIDATA_COMMONS_GALLERY = "P935"

const BAIDU_BAIKE_ENDPOINT = "https://baike.baidu.com/api/openapi/BaikeLemmaCardApi?scope=103&format=json&appid=379020&bk_length=1200&bk_key="
const CMA_SEARCH_ENDPOINT = "https://openaccess-api.clevelandart.org/api/artworks/?has_image=1&limit=12&q="
const OPENMEME_DATA_PATH = "res://assets/data/openmeme/memes.json"
const OPENMEME_IMAGE_BASE = "https://quwo343-sketch.github.io/OpenMeme/"
const OPENMEME_CAT_ZH = {
  "abstract": "抽象文化",
  "video": "名场面视频",
  "slang": "网络热词",
  "image": "经典表情包",
  "homophone": "谐音梗",
}
const CURATED_ZH_TOPICS = [
  "北京故宫", "敦煌莫高窟", "清明上河图", "千里江山图", "兵马俑",
  "三星堆遗址", "万里长城", "青花瓷", "良渚文化", "丝绸之路",
  "阿尔伯特·爱因斯坦", "文森特·梵高", "列奥纳多·达·芬奇", "莫扎特",
  "量子力学", "相对论", "黑洞", "太阳系", "宇宙大爆炸", "古埃及"
]
const CURATED_CMA_QUERIES = [
  "china", "landscape", "impressionism", "portrait", "bronze",
  "ceramic", "japan", "flower", "scroll", "egypt"
]

var data_source: String = "auto" # "auto" | "wiki" | "baidu" | "cma" | "openmeme"
var _openmeme_loaded: bool = false
var _openmeme_items: Array = []
var _openmeme_by_title: Dictionary = {}
var _openmeme_by_alias: Dictionary = {}
var _openmeme_lock := Mutex.new()

var lang = TranslationServer.get_locale()
var _variant_param = "&variant=zh-cn&converttitles=1" if lang.begins_with("zh") else ""
var _uselang = "zh-cn" if lang.begins_with("zh") else lang
var wikipedia_prefix = "https://" + lang + ".wikipedia.org/" + ("zh-cn/" if lang.begins_with("zh") else "wiki/")
var search_endpoint = "https://" + lang + ".wikipedia.org/w/api.php?action=query&format=json&list=search&srprop=title&origin=*" + _variant_param + "&srsearch="
var random_endpoint = "https://" + lang + ".wikipedia.org/w/api.php?action=query&format=json&generator=random&grnnamespace=0&prop=info&origin=*" + _variant_param

var wikitext_endpoint = "https://" + lang + ".wikipedia.org/w/api.php?action=query&prop=revisions|extracts|pageprops&ppprop=wikibase_item&explaintext=true&rvprop=content&format=json&redirects=1&origin=*" + _variant_param + "&titles="
var images_endpoint = "https://" + lang + ".wikipedia.org/w/api.php?action=query&prop=imageinfo&iiprop=extmetadata|url&iiurlwidth=640&iiextmetadatafilter=LicenseShortName|Artist&format=json&redirects=1&origin=*" + _variant_param + "&titles="
var wikidata_endpoint = "https://www.wikidata.org/w/api.php?action=wbgetclaims&uselang=" + _uselang + "&format=json&origin=*&entity="

var wikimedia_commons_category_images_endpoint = "https://commons.wikimedia.org/w/api.php?action=query&uselang=" + _uselang + "&generator=categorymembers&gcmtype=file&gcmlimit=max&prop=imageinfo&iiprop=url|extmetadata&iiurlwidth=640&iiextmetadatafilter=Artist|LicenseShortName&format=json&origin=*&gcmtitle="
var wikimedia_commons_gallery_images_endpoint = "https://commons.wikimedia.org/w/api.php?action=query&uselang=" + _uselang + "&generator=images&gimlimit=max&prop=imageinfo&iiprop=url|extmetadata&iiurlwidth=640&iiextmetadatafilter=Artist|LicenseShortName&format=json&origin=*&titles="

var _fs_lock = Mutex.new()
var _results_lock = Mutex.new()
var _results = {}

var _network_request_thread: Thread
var NETWORK_QUEUE = "Network"

func _ready():
  var ds = SettingsManager.get_settings("data")
  if ds and ds.has("data_source"):
    data_source = str(ds["data_source"])
  if Util.is_using_threads():
    _network_request_thread = Thread.new()
    _network_request_thread.start(_network_request_thread_loop)

func set_data_source(src: String) -> void:
  data_source = src
  var ds = SettingsManager.get_settings("data")
  if not ds:
    ds = {"auto_limit_cache": true, "cache_limit_size": 4000000000}
  ds["data_source"] = src
  SettingsManager.save_settings("data", ds)

func get_data_source() -> String:
  return data_source

func _exit_tree():
  WorkQueue.set_quitting()
  if _network_request_thread:
    _network_request_thread.wait_to_finish()

func _delayed_advance_queue():
  Util.delay_msec(REQUEST_DELAY_MS)

func _network_request_thread_loop():
  while not WorkQueue.get_quitting():
    _network_request_item()

func _process(delta: float):
  if not Util.is_using_threads():
    _network_request_item()

func _network_request_item():
    var item = WorkQueue.process_queue(NETWORK_QUEUE)
    if not item:
      return
    elif item[0] == "fetch_wikitext":
      _fetch_wikitext(item[1], item[2])
    elif item[0] == "fetch_search":
      _fetch_search(item[1], item[2])
    elif item[0] == "fetch_random":
      _fetch_random(item[1])
    elif item[0] == "fetch_images":
      _fetch_images(item[1], item[2])
    elif item[0] == "fetch_commons_images":
      _fetch_commons_images(item[1], item[2])
    elif item[0] == "fetch_wikidata":
      _fetch_wikidata(item[1], item[2])
    elif item[0] == "fetch_continue":
      _dispatch_request(item[1], item[2], item[3])

func set_language(language: String):
  lang = language
  var vparam = "&variant=zh-cn&converttitles=1" if language.begins_with("zh") else ""
  var ulang = "zh-cn" if language.begins_with("zh") else language
  wikipedia_prefix = "https://" + language + ".wikipedia.org/" + ("zh-cn/" if language.begins_with("zh") else "wiki/")
  search_endpoint = "https://" + language + ".wikipedia.org/w/api.php?action=query&format=json&list=search&srprop=title&origin=*" + vparam + "&srsearch="
  random_endpoint = "https://" + language + ".wikipedia.org/w/api.php?action=query&format=json&generator=random&grnnamespace=0&prop=info&origin=*" + vparam
  wikitext_endpoint = "https://" + language + ".wikipedia.org/w/api.php?action=query&prop=revisions|extracts|pageprops&ppprop=wikibase_item&explaintext=true&rvprop=content&format=json&redirects=1&origin=*" + vparam + "&titles="
  images_endpoint = "https://" + language + ".wikipedia.org/w/api.php?action=query&prop=imageinfo&iiprop=extmetadata|url&iiurlwidth=640&iiextmetadatafilter=LicenseShortName|Artist&format=json&redirects=1&origin=*" + vparam + "&titles="
  wikidata_endpoint = "https://www.wikidata.org/w/api.php?action=wbgetclaims&uselang=" + ulang + "&format=json&origin=*&entity="
  wikimedia_commons_category_images_endpoint = "https://commons.wikimedia.org/w/api.php?action=query&uselang=" + ulang + "&generator=categorymembers&gcmtype=file&gcmlimit=max&prop=imageinfo&iiprop=url|extmetadata&iiurlwidth=640&iiextmetadatafilter=Artist|LicenseShortName&format=json&origin=*&gcmtitle="
  wikimedia_commons_gallery_images_endpoint = "https://commons.wikimedia.org/w/api.php?action=query&uselang=" + ulang + "&generator=images&gimlimit=max&prop=imageinfo&iiprop=url|extmetadata&iiurlwidth=640&iiextmetadatafilter=Artist|LicenseShortName&format=json&origin=*&titles="

func fetch(titles, ctx):
  # queue wikitext fetch in front of queue to improve next exhibit load time
  WorkQueue.add_item(NETWORK_QUEUE, ["fetch_wikitext", titles, ctx], null, true)

func fetch_search(title, ctx):
  WorkQueue.add_item(NETWORK_QUEUE, ["fetch_search", title, ctx], null, true)

func fetch_random(ctx):
  WorkQueue.add_item(NETWORK_QUEUE, ["fetch_random", ctx], null, true)

func fetch_images(titles, ctx):
  WorkQueue.add_item(NETWORK_QUEUE, ["fetch_images", titles, ctx])

func fetch_wikidata(titles, ctx):
  WorkQueue.add_item(NETWORK_QUEUE, ["fetch_wikidata", titles, ctx])

func fetch_commons_images(titles, ctx):
  WorkQueue.add_item(NETWORK_QUEUE, ["fetch_commons_images", titles, ctx])

func _fetch_continue(url, ctx, caller_ctx, queue):
  WorkQueue.add_item(NETWORK_QUEUE, ["fetch_continue", url, ctx, caller_ctx], queue)

const LOCATION_STR = "location: "
func _get_location_header(headers):
  for header in headers:
    if header.begins_with(LOCATION_STR):
      return header.substr(LOCATION_STR.length())

func _join_titles(titles):
  return "|".join(titles.map(func(t): return t.uri_encode()))

func _read_from_cache(title, prefix=wikipedia_prefix):
  if Util.is_web():
    return null
  _fs_lock.lock()
  var json = DataManager.load_json_data(prefix + title)
  _fs_lock.unlock()
  if json:
    _results_lock.lock()
    _results[title] = json
    _results_lock.unlock()
  return json

func _get_uncached_titles(titles, prefix = wikipedia_prefix):
  var new_titles = []
  for title in titles:
    if title == "":
      continue
    if not get_result(title):
      var cached = _read_from_cache(title, prefix)
      if not cached:
        new_titles.append(title)
  return new_titles

func _fetch_images(files, context):
  var new_files = _get_uncached_titles(files)

  if len(new_files) == 0:
    call_deferred("emit_signal", "images_complete", files, context)
    return

  if len(new_files) > MAX_BATCH_SIZE:
    fetch_images(new_files.slice(MAX_BATCH_SIZE), context)
    new_files = new_files.slice(0, MAX_BATCH_SIZE)

  var url = images_endpoint + _join_titles(new_files)
  var ctx = {
    "files": files,
    "new_files": new_files,
    "queue": WorkQueue.get_current_exhibit()
  }

  _dispatch_request(url, ctx, context)

func _get_commons_url(category):
  if category.begins_with("Category:"):
    return wikimedia_commons_category_images_endpoint
  else:
    return wikimedia_commons_gallery_images_endpoint

func _fetch_commons_images(category, context):
  var new_category = _get_uncached_titles([category], WIKIMEDIA_COMMONS_PREFIX)

  if len(new_category) == 0:
    var result = get_result(category)
    if result and result.has("images"):
      for image in result.images:
        if not _read_from_cache(image, WIKIMEDIA_COMMONS_PREFIX):
          push_error("unable to read image from cache. category=%s image=%s" % [category, image])
      call_deferred("emit_signal", "commons_images_complete", result.images, context)
      return

  var url = _get_commons_url(category) + category.uri_encode()
  var ctx = {
    "category": category,
    "queue": WorkQueue.get_current_exhibit()
  }

  _dispatch_request(url, ctx, context)

func _fetch_wikidata(entity, context):
  var new_entity = _get_uncached_titles([entity], WIKIDATA_PREFIX)

  if len(new_entity) == 0:
    call_deferred("emit_signal", "wikidata_complete", entity, context)
    return

  var url = wikidata_endpoint + entity.uri_encode()
  var ctx = {
    "entity": entity
  }

  _dispatch_request(url, ctx, context)

func _ensure_openmeme_loaded() -> void:
  _openmeme_lock.lock()
  if _openmeme_loaded:
    _openmeme_lock.unlock()
    return
  _openmeme_loaded = true
  if not FileAccess.file_exists(OPENMEME_DATA_PATH):
    _openmeme_lock.unlock()
    return
  var f := FileAccess.open(OPENMEME_DATA_PATH, FileAccess.READ)
  if not f:
    _openmeme_lock.unlock()
    return
  var parsed = JSON.parse_string(f.get_as_text())
  f.close()
  if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("items") or typeof(parsed["items"]) != TYPE_ARRAY:
    _openmeme_lock.unlock()
    return
  _openmeme_items = parsed["items"]
  for it in _openmeme_items:
    if typeof(it) != TYPE_DICTIONARY:
      continue
    var t: String = str(it.get("title", "")).strip_edges()
    if t.is_empty():
      continue
    _openmeme_by_title[t] = it
    _openmeme_by_alias[t.to_lower()] = t
    var aliases = it.get("aliases", [])
    if typeof(aliases) == TYPE_ARRAY:
      for al in aliases:
        var als: String = str(al).strip_edges().to_lower()
        if not als.is_empty() and not _openmeme_by_alias.has(als):
          _openmeme_by_alias[als] = t
  _openmeme_lock.unlock()

func get_openmeme_random_title() -> String:
  _ensure_openmeme_loaded()
  if _openmeme_items.size() == 0:
    return ""
  var pick = _openmeme_items[randi() % _openmeme_items.size()]
  return str(pick.get("title", ""))

func _find_openmeme_title(query: String) -> String:
  _ensure_openmeme_loaded()
  var q: String = query.strip_edges()
  if q.is_empty():
    return ""
  if _openmeme_by_title.has(q):
    return q
  var ql: String = q.to_lower()
  if _openmeme_by_alias.has(ql):
    return str(_openmeme_by_alias[ql])
  for it in _openmeme_items:
    var t: String = str(it.get("title", ""))
    if t.to_lower().find(ql) >= 0:
      return t
    var te: String = str(it.get("title_en", ""))
    if te.to_lower().find(ql) >= 0:
      return t
    var aliases = it.get("aliases", [])
    if typeof(aliases) == TYPE_ARRAY:
      for al in aliases:
        if str(al).to_lower().find(ql) >= 0:
          return t
  for it in _openmeme_items:
    var s: String = str(it.get("summary_zh", "")) + " " + " ".join(it.get("tags", []))
    if s.to_lower().find(ql) >= 0:
      return str(it.get("title", ""))
  return ""

func _resolve_openmeme_exhibit(title: String, caller_ctx) -> bool:
  _ensure_openmeme_loaded()
  if not _openmeme_by_title.has(title):
    return false
  var it: Dictionary = _openmeme_by_title[title]
  var cat_key: String = str(it.get("category", ""))
  var cat_zh: String = OPENMEME_CAT_ZH.get(cat_key, cat_key)
  var yr: String = str(it.get("origin_year", ""))
  var plat: String = str(it.get("origin_platform", ""))
  var region_zh: String = "中文互联网" if str(it.get("region", "")) == "CN" else "海外互联网"
  var lvl: int = int(it.get("abstract_level", 3))
  var stars: String = "★".repeat(clampi(lvl, 1, 5))

  var parts: Array[String] = []
  var meta_bits: Array[String] = []
  if not yr.is_empty():
    meta_bits.append(yr + " 年")
  if not plat.is_empty():
    meta_bits.append(plat)
  if not cat_zh.is_empty():
    meta_bits.append(cat_zh)
  meta_bits.append(region_zh)
  parts.append("【" + " · ".join(meta_bits) + "】  抽象指数：" + stars)

  var title_en: String = str(it.get("title_en", "")).strip_edges()
  if not title_en.is_empty():
    parts.append(title_en)

  var aliases = it.get("aliases", [])
  if typeof(aliases) == TYPE_ARRAY and aliases.size() > 0:
    parts.append("又名：" + " / ".join(aliases))

  var summary: String = str(it.get("summary_zh", "")).strip_edges()
  if not summary.is_empty():
    parts.append("\n" + summary)

  var story: String = str(it.get("origin_story", "")).strip_edges()
  if not story.is_empty():
    parts.append("\n【起源与演变】\n" + story)

  var quotes = it.get("quotes", [])
  if typeof(quotes) == TYPE_ARRAY and quotes.size() > 0:
    var q_lines: Array[String] = []
    for q in quotes:
      q_lines.append("· " + str(q))
    parts.append("\n【经典名句】\n" + "\n".join(q_lines))

  var tags = it.get("tags", [])
  if typeof(tags) == TYPE_ARRAY and tags.size() > 0:
    parts.append("\n【馆藏标签】" + " · ".join(tags))

  var src_label: String = str(it.get("source_name", "OpenMeme 热梗博物馆"))
  parts.append("\n（数据来源：" + src_label + " · MIT 开源档案）")

  var extract_text: String = "\n".join(parts)
  _set_page_field(title, "extract", extract_text)
  _set_page_field(title, "wikitext", "")

  # Related meme links for seamless endless archway exploration
  var same_cat: Array = []
  var others: Array = []
  for other in _openmeme_items:
    var ot: String = str(other.get("title", "")).strip_edges()
    if ot.is_empty() or ot == title:
      continue
    if str(other.get("category", "")) == cat_key:
      same_cat.append(ot)
    else:
      others.append(ot)
  same_cat.shuffle()
  others.shuffle()
  var related: Array = []
  for t in same_cat:
    if related.size() >= 8:
      break
    related.append(t)
  for t in others:
    if related.size() >= 12:
      break
    related.append(t)
  _set_page_field(title, "links", related)

  var img_rel: String = str(it.get("image", "")).strip_edges()
  if not img_rel.is_empty():
    var img_url: String = img_rel
    if not img_url.begins_with("http"):
      img_url = OPENMEME_IMAGE_BASE + img_rel.trim_prefix("./")
    var fake_file: String = "File:OpenMeme_" + str(it.get("id", title.hash())) + ".jpg"
    _set_page_field(fake_file, "src", img_url)
    _set_page_field(fake_file, "license_short_name", "MIT (OpenMeme)")
    _set_page_field(fake_file, "artist", "OpenMeme 热梗博物馆")
    _set_page_field(title, "images", [fake_file])
    call_deferred("emit_signal", "images_complete", [fake_file], caller_ctx)

  call_deferred("emit_signal", "wikitext_complete", [title], caller_ctx)
  return true

func _fetch_search(title, context):
  if data_source == "openmeme":
    var found: String = _find_openmeme_title(title)
    call_deferred("emit_signal", "search_complete", found if not found.is_empty() else null, context)
    return
  if data_source == "baidu":
    var baidu_url = BAIDU_BAIKE_ENDPOINT + title.uri_encode()
    _dispatch_request(baidu_url, {"baidu_mode": "search", "query": title}, context)
    return
  if data_source == "cma":
    var cma_url = CMA_SEARCH_ENDPOINT + title.uri_encode()
    _dispatch_request(cma_url, {"cma_mode": "search", "query": title}, context)
    return
  var url = search_endpoint + title.uri_encode()
  var ctx = {"search_query": title}
  _dispatch_request(url, ctx, context)

func _fetch_random(context):
  if data_source == "openmeme":
    var pick: String = get_openmeme_random_title()
    call_deferred("emit_signal", "random_complete", pick if not pick.is_empty() else null, context)
    return
  if data_source == "baidu":
    var pick: String = CURATED_ZH_TOPICS[randi() % CURATED_ZH_TOPICS.size()]
    call_deferred("emit_signal", "random_complete", pick, context)
    return
  if data_source == "cma":
    var pick: String = CURATED_CMA_QUERIES[randi() % CURATED_CMA_QUERIES.size()]
    call_deferred("emit_signal", "random_complete", pick, context)
    return
  var url = random_endpoint
  var ctx = {"is_random": true}
  _dispatch_request(url, ctx, context)

func _fetch_wikitext(titles, context):
  var new_titles = _get_uncached_titles(titles)

  if len(new_titles) == 0:
    call_deferred("emit_signal", "wikitext_complete", titles, context)
    return

  if len(new_titles) > MAX_BATCH_SIZE:
    push_error("Too many page requests at once")
    return

  # Always resolve exact OpenMeme exhibit titles offline immediately (works even in auto mode)
  _ensure_openmeme_loaded()
  if _openmeme_by_title.has(new_titles[0]):
    _resolve_openmeme_exhibit(new_titles[0], context)
    return

  if data_source == "openmeme":
    var found: String = _find_openmeme_title(new_titles[0])
    if not found.is_empty() and _resolve_openmeme_exhibit(found, context):
      return
    call_deferred("emit_signal", "wikitext_failed", new_titles, "Missing")
    return
  if data_source == "baidu":
    var t: String = new_titles[0]
    _dispatch_request(BAIDU_BAIKE_ENDPOINT + t.uri_encode(), {"baidu_mode": "exhibit", "titles": titles, "new_titles": new_titles, "query": t}, context)
    return
  if data_source == "cma":
    var t: String = new_titles[0]
    _dispatch_request(CMA_SEARCH_ENDPOINT + t.uri_encode(), {"cma_mode": "exhibit", "titles": titles, "new_titles": new_titles, "query": t}, context)
    return

  var url = wikitext_endpoint + _join_titles(new_titles)
  var ctx = {
    "titles": titles,
    "new_titles": new_titles,
  }

  # dispatching mediawiki request
  _dispatch_request(url, ctx, context)

func get_result(title):
  var res = null
  _results_lock.lock()
  if _results.has(title):
    var result = _results[title]
    if result.has("normalized"):
      if _results.has(result.normalized):
        res = _results[result.normalized]
      else:
        res = null
    else:
      res = result
  _results_lock.unlock()
  return res

func _dispatch_request(url, ctx, caller_ctx):
  ctx.url = url

  var handle_result = func(result):
    if result[0] != OK:
      push_error("failed to send http request ", result[0], " ", url)
      if data_source == "auto" and url.begins_with(search_endpoint) and ctx.has("search_query"):
        var q: String = ctx["search_query"]
        _dispatch_request(BAIDU_BAIKE_ENDPOINT + q.uri_encode(), {"baidu_mode": "search", "query": q}, caller_ctx)
        return
      if data_source == "auto" and url.begins_with(random_endpoint):
        var pick: String = CURATED_ZH_TOPICS[randi() % CURATED_ZH_TOPICS.size()]
        call_deferred("emit_signal", "random_complete", pick, caller_ctx)
        return
      if data_source == "auto" and url.begins_with(wikitext_endpoint) and ctx.has("new_titles") and ctx.new_titles.size() > 0:
        var t: String = ctx.new_titles[0]
        _dispatch_request(BAIDU_BAIKE_ENDPOINT + t.uri_encode(), {"baidu_mode": "exhibit", "titles": ctx.titles, "new_titles": ctx.new_titles, "query": t}, caller_ctx)
        return
      _delayed_advance_queue()
    else:
      _on_request_completed_wrapper(result[0], result[1], result[2], result[3], ctx, caller_ctx)

  if Util.is_web():
    RequestSync.request_async(url).completed.connect(handle_result)
  else:
    handle_result.call(RequestSync.request(url))

func _set_page_field(title, field, value):
  _results_lock.lock()
  if not _results.has(title):
    _results[title] = {}
  _results[title][field] = value
  _results_lock.unlock()

func _append_page_field(title, field, values):
  _results_lock.lock()
  if not _results.has(title):
    _results[title] = {}
  if not _results[title].has(field):
    _results[title][field] = []
  _results[title][field].append_array(values)
  _results_lock.unlock()

func _get_json(body):
  var test_json_conv = JSON.new()
  var body_string = body.get_string_from_utf8()
  test_json_conv.parse(body_string)
  return test_json_conv.get_data()

func _filter_links_ns(links):
  var agg = []
  for link in links:
    if link.has("ns") and link.has("title") and link.ns == 0:
      agg.append(link.title)
  return agg

func _normalize_article_title(title):
  var new_title = title.replace("_", " ").uri_decode()
  var title_fragments = new_title.split("#")
  return title_fragments[0]

func _on_request_completed_wrapper(result, response_code, headers, body, ctx, caller_ctx):
  if _on_request_completed(result, response_code, headers, body, ctx, caller_ctx):
    _delayed_advance_queue()

func _on_request_completed(result, response_code, headers, body, ctx, caller_ctx):
  if ctx.url.begins_with(BAIDU_BAIKE_ENDPOINT):
    return _on_baidu_request_complete(result, response_code, body, ctx, caller_ctx)
  if ctx.url.begins_with(CMA_SEARCH_ENDPOINT):
    return _on_cma_request_complete(result, response_code, body, ctx, caller_ctx)

  if result != 0 or response_code != 200:
    if response_code != 404:
      push_error("error in request ", result, " ", response_code, " ", ctx.url)
    if data_source == "auto" and ctx.url.begins_with(search_endpoint) and ctx.has("search_query"):
      var q: String = ctx["search_query"]
      _dispatch_request(BAIDU_BAIKE_ENDPOINT + q.uri_encode(), {"baidu_mode": "search", "query": q}, caller_ctx)
      return false
    if data_source == "auto" and ctx.url.begins_with(random_endpoint):
      var pick: String = CURATED_ZH_TOPICS[randi() % CURATED_ZH_TOPICS.size()]
      call_deferred("emit_signal", "random_complete", pick, caller_ctx)
      return true
    if data_source == "auto" and ctx.url.begins_with(wikitext_endpoint):
      if ctx.has("new_titles") and ctx.new_titles.size() > 0:
        var t: String = ctx.new_titles[0]
        _dispatch_request(BAIDU_BAIKE_ENDPOINT + t.uri_encode(), {"baidu_mode": "exhibit", "titles": ctx.titles, "new_titles": ctx.new_titles, "query": t}, caller_ctx)
        return false
      call_deferred("emit_signal", "wikitext_failed", ctx.new_titles, str(response_code))
    return true

  var res = _get_json(body)

  if res.has("query"):
    var query = res.query

    # handle the canonical names
    if query.has("normalized"):
      var normalized = query.normalized
      for title in normalized:
        _set_page_field(title.from, "normalized", title.to)

    if query.has("redirects"):
      var redirects = query.redirects
      for title in redirects:
        _set_page_field(title.from, "normalized", title.to)

  # wikipedia request must have "query" object.
  # wikidata does not need to have it
  elif not ctx.url.begins_with(wikidata_endpoint):
    return true

  if ctx.url.begins_with(wikitext_endpoint):
    return _on_wikitext_request_complete(res, ctx, caller_ctx)
  elif ctx.url.begins_with(images_endpoint):
    return _on_images_request_complete(res, ctx, caller_ctx)
  elif ctx.url.begins_with(wikidata_endpoint):
    return _on_wikidata_request_complete(res, ctx, caller_ctx)
  elif ctx.url.begins_with(wikimedia_commons_category_images_endpoint):
    return _on_commons_images_request_complete(res, ctx, caller_ctx)
  elif ctx.url.begins_with(wikimedia_commons_gallery_images_endpoint):
    return _on_commons_images_request_complete(res, ctx, caller_ctx)
  elif ctx.url.begins_with(search_endpoint):
    return _on_search_request_complete(res, ctx, caller_ctx)
  elif ctx.url.begins_with(random_endpoint):
    return _on_random_request_complete(res, ctx, caller_ctx)

func _dispatch_continue(continue_fields, base_url, titles, ctx, caller_ctx):
  var continue_url = base_url
  if typeof(titles) == TYPE_ARRAY:
    continue_url += _join_titles(titles)
  else:
    continue_url += titles.uri_encode()

  for field in continue_fields.keys():
    continue_url += "&" + field + "=" + continue_fields[field].uri_encode()
  ctx.url = continue_url

  _fetch_continue(continue_url, ctx, caller_ctx, ctx.queue)
  return false

func _cache_all(titles, prefix = wikipedia_prefix):
  for title in titles:
    var result = get_result(title)
    if result != null:
      _fs_lock.lock()
      DataManager.save_json_data(prefix + title, result)
      _fs_lock.unlock()

func _get_original_title(query, title):
  if query.has("normalized"):
    for t in query.normalized:
      if t.to == title:
        return t.from
  if query.has("redirects"):
    for t in query.redirects:
      if t.to == title:
        return t.from
  return title

func _on_wikitext_request_complete(res, ctx, caller_ctx):
  # store the information we did get
  if res.query.has("pages"):
    var pages = res.query.pages
    for page_id in pages.keys():
      var page = pages[page_id]

      # emit failed signal for a missing page (in auto mode, fall back to Baidu Baike first)
      if page.has("missing"):
        var original_title = _get_original_title(res.query, page.title)
        if data_source == "auto" and str(original_title).strip_edges() != "":
          _dispatch_request(
            BAIDU_BAIKE_ENDPOINT + str(original_title).uri_encode(),
            {"baidu_mode": "exhibit", "titles": ctx.titles, "new_titles": [original_title], "query": original_title},
            caller_ctx
          )
          ctx.new_titles.erase(original_title)
          ctx.titles.erase(original_title)
          continue
        call_deferred("emit_signal", "wikitext_failed", [original_title], "Missing")
        ctx.new_titles.erase(original_title)
        ctx.titles.erase(original_title)
        continue

      if page.has("revisions"):
        var revisions = page.revisions
        _set_page_field(page.title, "wikitext", revisions[0]["*"])
      if page.has("extract"):
        _set_page_field(page.title, "extract", page.extract)
      if page.has("pageprops") and page.pageprops.has("wikibase_item"):
        var item = page.pageprops.wikibase_item
        _set_page_field(page.title, "wikidata_entity", item)

  # handle continues
  if res.has("continue"):
    return _dispatch_continue(res.continue, wikitext_endpoint, ctx.new_titles, ctx, caller_ctx)
  else:
    _cache_all(ctx.new_titles)
    call_deferred("emit_signal", "wikitext_complete", ctx.titles, caller_ctx)
    # wikitext ignores queue, so return false to prevent queue advance after completion
    return false

func _on_images_request_complete(res, ctx, caller_ctx):
  # store the information we did get
  var file_batch = []

  if res.query.has("pages"):
    var pages = res.query.pages
    for page_id in pages.keys():
      var page = pages[page_id]
      var file = page.title
      if not page.has("imageinfo"):
        continue
      file_batch.append(_get_original_title(res.query, file))
      for info in page.imageinfo:
        if info.has("extmetadata"):
          var md = info.extmetadata
          if md.has("LicenseShortName"):
            _set_page_field(file, "license_short_name", md.LicenseShortName.value)
          if md.has("Artist"):
            _set_page_field(file, "artist", md.Artist.value)
        if info.has("thumburl"):
          _set_page_field(file, "src", info.thumburl)

  if len(file_batch) > 0:
    _cache_all(file_batch)
    call_deferred("emit_signal", "images_complete", file_batch, caller_ctx)

  # handle continues
  if res.has("continue"):
    return _dispatch_continue(res.continue, images_endpoint, ctx.new_files, ctx, caller_ctx)
  else:
    return true

func _on_commons_images_request_complete(res, ctx, caller_ctx):
  var file_batch = []

  if res.query.has("pages"):
    var pages = res.query.pages
    for page_id in pages.keys():
      var page = pages[page_id]
      var file = page.title
      if not page.has("imageinfo"):
        continue
      for info in page.imageinfo:
        if info.has("extmetadata"):
          var md = info.extmetadata
          if md.has("LicenseShortName"):
            _set_page_field(file, "license_short_name", md.LicenseShortName.value)
          if md.has("Artist"):
            _set_page_field(file, "artist", md.Artist.value)
        if info.has("thumburl"):
          _set_page_field(file, "src", info.thumburl)
        file_batch.append(file)
        _append_page_field(ctx.category, "images", [file])

  if len(file_batch) > 0:
    _cache_all(file_batch, WIKIMEDIA_COMMONS_PREFIX)
    call_deferred("emit_signal", "commons_images_complete", file_batch, caller_ctx)

  # handle continues
  if res.has("continue") and len(get_result(ctx.category).images) <= Util.get_max_slots_per_exhibit():
    return _dispatch_continue(res.continue, _get_commons_url(ctx.category), ctx.category, ctx, caller_ctx)
  else:
    _cache_all([ctx.category], WIKIMEDIA_COMMONS_PREFIX)
    return true

func _on_wikidata_request_complete(res, ctx, caller_ctx):
  # store the information we did get
  if res.has("claims"):
    if res.claims.has(WIKIDATA_COMMONS_CATEGORY):
      var claims = res.claims[WIKIDATA_COMMONS_CATEGORY]
      if len(claims) > 0:
        var claim = claims[0]
        var value = claim.mainsnak.datavalue.value
        _set_page_field(ctx.entity, "commons_category", "Category:" + value)
    if res.claims.has(WIKIDATA_COMMONS_GALLERY):
      var claims = res.claims[WIKIDATA_COMMONS_GALLERY]
      if len(claims) > 0:
        var claim = claims[0]
        var value = claim.mainsnak.datavalue.value
        _set_page_field(ctx.entity, "commons_gallery", value)

  _cache_all([ctx.entity], WIKIDATA_PREFIX)
  call_deferred("emit_signal", "wikidata_complete", ctx.entity, caller_ctx)
  return true

func _on_search_request_complete(res, ctx, caller_ctx):
  if res.query.has("search"):
    if len(res.query.search) > 0:
      var result_title = res.query.search[0].title
      call_deferred("emit_signal", "search_complete", result_title, caller_ctx)
      return true
  call_deferred("emit_signal", "search_complete", null, caller_ctx)
  return true

func _on_random_request_complete(res, ctx, caller_ctx):
  if res.query.has("pages"):
    var pages = res.query.pages
    for page_id in pages.keys():
      var result_title = pages[page_id].title
      call_deferred("emit_signal", "random_complete", result_title, caller_ctx)
      return true
  call_deferred("emit_signal", "random_complete", null, caller_ctx)
  return true

func _on_baidu_request_complete(result, response_code, body, ctx, caller_ctx):
  if result != 0 or response_code != 200:
    if ctx.get("baidu_mode") == "search":
      call_deferred("emit_signal", "search_complete", null, caller_ctx)
    elif ctx.get("baidu_mode") == "exhibit":
      call_deferred("emit_signal", "wikitext_failed", ctx.get("new_titles", []), "Baidu " + str(response_code))
    return true

  var res = _get_json(body)
  if typeof(res) != TYPE_DICTIONARY or not res.has("title") or str(res.get("title", "")).is_empty():
    if ctx.get("baidu_mode") == "search":
      call_deferred("emit_signal", "search_complete", null, caller_ctx)
    elif ctx.get("baidu_mode") == "exhibit":
      call_deferred("emit_signal", "wikitext_failed", ctx.get("new_titles", []), "Baidu Missing")
    return true

  var canonical_title: String = str(res["title"])
  if ctx.get("baidu_mode") == "search":
    call_deferred("emit_signal", "search_complete", canonical_title, caller_ctx)
    return true

  var query_title: String = str(ctx.get("query", canonical_title))
  if query_title != canonical_title:
    _set_page_field(query_title, "normalized", canonical_title)

  var desc: String = str(res.get("desc", ""))
  var abstract_text: String = str(res.get("abstract", ""))
  var combined: String = ""
  if not desc.is_empty():
    combined += desc + "\n\n"
  combined += abstract_text
  _set_page_field(canonical_title, "extract", combined)
  _set_page_field(canonical_title, "wikitext", "")

  var img_url: String = str(res.get("image", ""))
  if not img_url.is_empty():
    var fake_file := "File:百度百科_" + canonical_title + ".jpg"
    _set_page_field(fake_file, "src", img_url)
    _set_page_field(fake_file, "license_short_name", "百度百科")
    _set_page_field(fake_file, "artist", "百度百科词条主图")
    _set_page_field(canonical_title, "images", [fake_file])
    call_deferred("emit_signal", "images_complete", [fake_file], caller_ctx)

  _cache_all(ctx.get("new_titles", [canonical_title]))
  call_deferred("emit_signal", "wikitext_complete", ctx.get("titles", [canonical_title]), caller_ctx)
  return false

func _on_cma_request_complete(result, response_code, body, ctx, caller_ctx):
  if result != 0 or response_code != 200:
    if ctx.get("cma_mode") == "search":
      call_deferred("emit_signal", "search_complete", null, caller_ctx)
    elif ctx.get("cma_mode") == "exhibit":
      call_deferred("emit_signal", "wikitext_failed", ctx.get("new_titles", []), "CMA " + str(response_code))
    return true

  var res = _get_json(body)
  if typeof(res) != TYPE_DICTIONARY or not res.has("data") or typeof(res["data"]) != TYPE_ARRAY or res["data"].size() == 0:
    if ctx.get("cma_mode") == "search":
      call_deferred("emit_signal", "search_complete", null, caller_ctx)
    elif ctx.get("cma_mode") == "exhibit":
      call_deferred("emit_signal", "wikitext_failed", ctx.get("new_titles", []), "CMA Empty")
    return true

  var query_title: String = str(ctx.get("query", "CMA"))
  if ctx.get("cma_mode") == "search":
    call_deferred("emit_signal", "search_complete", query_title, caller_ctx)
    return true

  var works: Array = res["data"]
  var lines: Array[String] = ["克利夫兰艺术博物馆 CC0 开放馆藏专题：" + query_title]
  var file_batch: Array = []
  for w in works:
    if typeof(w) != TYPE_DICTIONARY:
      continue
    var wt: String = str(w.get("title", "Untitled"))
    var wdate: String = str(w.get("creation_date", ""))
    var wtech: String = str(w.get("technique", ""))
    var wdesc: String = str(w.get("description", ""))
    var artist_str := ""
    var creators = w.get("creators", [])
    if typeof(creators) == TYPE_ARRAY and creators.size() > 0 and typeof(creators[0]) == TYPE_DICTIONARY:
      artist_str = str(creators[0].get("description", ""))
    var summary := wt
    if not wdate.is_empty():
      summary += "（" + wdate + "）"
    if not wtech.is_empty():
      summary += " · " + wtech
    lines.append(summary)
    if not wdesc.is_empty() and wdesc != "null":
      lines.append(wdesc.left(240))

    var imgs = w.get("images", {})
    if typeof(imgs) == TYPE_DICTIONARY and imgs.has("web") and typeof(imgs["web"]) == TYPE_DICTIONARY:
      var web_url: String = str(imgs["web"].get("url", ""))
      if not web_url.is_empty():
        var fname := "File:" + wt + ".jpg"
        _set_page_field(fname, "src", web_url)
        _set_page_field(fname, "license_short_name", "CC0（克利夫兰艺术博物馆）")
        _set_page_field(fname, "artist", artist_str if not artist_str.is_empty() else "馆藏作品")
        file_batch.append(fname)

  _set_page_field(query_title, "extract", "\n\n".join(lines))
  _set_page_field(query_title, "wikitext", "")
  if file_batch.size() > 0:
    _set_page_field(query_title, "images", file_batch)
    call_deferred("emit_signal", "images_complete", file_batch, caller_ctx)

  _cache_all(ctx.get("new_titles", [query_title]))
  call_deferred("emit_signal", "wikitext_complete", ctx.get("titles", [query_title]), caller_ctx)
  return false
