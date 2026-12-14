# 参考 README 中的链接
let group = "4677213" # Zotero 中文 CSL 开发组
let collection = "ZLAYMIUR" # GB/T 7714 → GB/T 7714—2025

# Send a read request to the Zotero Local API
# https://www.zotero.org/support/dev/web_api/v3/basics#read_requests
def export-builtin [format: string]: nothing -> string {
  print --stderr $"Exporting as builtin ($format)…"
  http get $":23119/api/groups/($group)/collections/($collection)/items?v=3&format=($format)"
}

# Call the pull export API provided by Better BibTeX for Zotero
# https://retorque.re/zotero-better-bibtex/exporting/pull/
def export-better [format: string]: nothing -> string {
  print --stderr $"Exporting as better ($format)…"
  http post $":23119/better-bibtex/export?/group;id:($group)/collection;key:($collection)/.($format)" --content-type application/json {
    config: {
      preferences: {
        # 以下内容的更新方法：按 README 重新设置 Better BibTeX for Zotero，导出，从所得 JSON 中挑出有关项
        # 另外亦可参考源代码中的`preferences.yaml`和`*.pug`模板。
        # https://github.com/retorquere/zotero-better-bibtex/blob/master/content/Preferences/

        # 导出 → 字段
        skipFields: "",
        journalAbbreviation: "abbrev",
        language: "langid",
        DOIandURL: "both",

        # 导出 → 杂项
        qualityReport: true,
        exportTitlecase: "",
        exportBraceProtection: true,

        # 杂项 → 字段
        extraFieldAsNote: false,
      }
    }
  }
}

# Get the versions from various APIs
def "main versions" []: nothing -> record {
  {
    Zotero: (
      http get :23119/api/users/0/groups
      | metadata | get http_response.headers | where name == x-zotero-version | get 0.value
    ),
    "Better BibTeX for Zotero": (
      # https://retorque.re/zotero-better-bibtex/exporting/json-rpc/
      http post :23119/better-bibtex/json-rpc --content-type application/json { jsonrpc: "2.0", method: "api.ready" }
      | get result.betterbibtex
    ),
    translators: (
      # https://www.zotero.org/support/dev/client_coding/connector_http_server
      http post :23119/connector/getTranslators --content-type application/json {}
      # Zotero 的转换器会独立于 Zotero 更新，需将版本记录于 README
      # Better BibTeX for Zotero 提供的转换器与插件版本绑定，不必专门记录；但以防万一，也看看
      | where { $in.label in ["BibLaTeX", "CSL JSON", "Better BibLaTeX", "Better CSL JSON"] }
      # inRepository 表示是否源于 Zotero 官方仓库 https://github.com/zotero/translators
      | sort-by { [(not $in.inRepository), $in.label] }
      # lastUpdated 的时区是 UTC https://www.zotero.org/support/dev/translators#metadata
      # 大部分转换器的 lastUpdated 都是日期加时间，而 Better BibTeX for Zotero 的不带时间
      | each {|t| { $t.label: (if ":" in $t.lastUpdated { $t.lastUpdated + "Z" } else { $t.lastUpdated }) } }
      | into record
    ),
    "collection dateModified": (
      http get $":23119/api/groups/($group)/collections/($collection)/items?sort=dateModified&limit=1"
      | get 0.data.dateModified
      | into datetime | date to-timezone +08:00 | format date "%F %T %Z"
    ),
    "group dateModified": (
      http get $":23119/api/groups/($group)/items?sort=dateModified&limit=1"
      | get 0.data.dateModified
      | into datetime | date to-timezone +08:00 | format date "%F %T %Z"
    ),
  }
}

# 从 Zotero 导出数据文件
#
# 运行此脚本的要求：
# - Zotero 正在运行且启用了「设置 → 高级 → 允许此计算机上的其他应用程序与 Zotero 通讯」，参考 https://www.zotero.org/support/dev/web_api/v3/local_api
# - 安装了 Better BibTeX for Zotero 插件
# - 在 Zotero.org 上加入了中文 CSL 开发组，并且群组文库的内容已经同步进 Zotero
def main []: nothing -> nothing {
  cd ($env.CURRENT_FILE | path dirname | path dirname)

  export-builtin biblatex | save --force data/GB-T_7714—2025.builtin.bib
  export-builtin csljson | save --force data/GB-T_7714—2025.builtin.json

  export-better biblatex | save --force data/GB-T_7714—2025.better.bib
  export-better json | save --force data/GB-T_7714—2025.better.json

  uv run scripts/fmt_data.py
}
