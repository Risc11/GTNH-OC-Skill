# Third-Party Notices / 第三方声明

本仓库的代码与随仓库分发的文档之外，运行时会按需拉取第三方 API 文档。该文档不随本仓库分发。

## OpenComputers API Docs

- 项目：[GTNotLeisure/OpenComputers-API-Docs](https://github.com/GTNotLeisure/OpenComputers-API-Docs)
- 用途：供技能在需要精确 API 签名时按需克隆到本地 `api-docs/` 查询。
- 许可：**CC BY-NC-SA 4.0**（Attribution-NonCommercial-ShareAlike 4.0 International，署名—非商业性使用—相同方式共享 4.0 国际）。
  - 许可说明：https://creativecommons.org/licenses/by-nc-sa/4.0/
  - 完整文本见上游仓库 `LICENSE` 文件。
- 使用约束：
  - **署名**：保留来源与许可链接；
  - **非商业**：不得用于商业目的；
  - **相同方式共享**：对文档内容的修改或再分发需采用相同许可。
- 本仓库**不打包、不分发**该文档；`api-docs/` 已在 `.gitignore` 中，由 `scripts/sync_api_docs.ps1` 首次查询时从上游克隆，仅作本地只读缓存。
- 上游 README 的 License 链接指向 CC BY-NC-SA 4.0；GitHub 自动识别可能显示为 "Other/NOASSERTION"（CC 全文不在自动识别列表），以仓库内 `LICENSE` 文件为准。
