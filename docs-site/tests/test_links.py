import sys
import unittest
from pathlib import Path

from mkdocs.config import load_config
from mkdocs.structure.files import File, Files

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import hooks


class LinkRewritingTest(unittest.TestCase):
    def test_code_links_point_to_repository_and_keep_fragment(self):
        self.assertEqual(
            hooks.rewrite_link(
                "../../../force-app/integration/p360/classes/client/P360_RpcClient.cls#L23",
                "integrations/p360/kodegjennomgang.md",
            ),
            "https://github.com/navikt/crm-arbeidsforhold/blob/main/"
            "force-app/integration/p360/classes/client/P360_RpcClient.cls#L23",
        )

    def test_directory_links_use_repository_tree(self):
        self.assertEqual(
            hooks.rewrite_link("../bin/", "README.md"),
            "https://github.com/navikt/crm-arbeidsforhold/tree/main/bin/",
        )

    def test_diagram_links_open_generated_pages(self):
        self.assertEqual(
            hooks.rewrite_link("architecture/pakkeoversikt.mmd", "README.md"),
            "architecture/pakkeoversikt.mmd.md",
        )

    def test_generated_diagram_pages_link_to_diagram_overview(self):
        config = load_config(config_file=str(hooks.ROOT / "mkdocs.yml"))
        config.plugins._current_plugin = None
        sources = ["AAREGerDiagramApplication.mmd", "architecture/pakkeoversikt.mmd"]
        files = Files(
            [
                File(source, config.docs_dir, config.site_dir, config.use_directory_urls)
                for source in sources
            ]
        )
        generated = hooks.on_files(files, config)
        for source, target in zip(sources, ["diagramoversikt.md", "../diagramoversikt.md"]):
            with self.subTest(source=source):
                page = generated.get_file_from_path(source + ".md")
                self.assertIn(f"]({target})", page.content_string)

    def test_documentation_directory_links_resolve_to_index(self):
        self.assertEqual(
            hooks.rewrite_link("architecture/", "README.md"),
            "architecture/README.md",
        )

    def test_third_party_pdf_is_not_served_as_site_asset(self):
        self.assertEqual(
            hooks.rewrite_link("source/sif-api.pdf", "integrations/p360/README.md"),
            "https://github.com/navikt/crm-arbeidsforhold/blob/main/"
            "docs/integrations/p360/source/sif-api.pdf",
        )

    def test_regular_and_external_links_are_unchanged(self):
        for target in (
            "architecture/hele-loysinga.md#organisering",
            "#evidens",
            "https://example.org/a.mmd",
            "mailto:docs@example.org",
        ):
            with self.subTest(target=target):
                self.assertEqual(hooks.rewrite_link(target, "README.md"), target)

    def test_fenced_code_is_not_rewritten(self):
        markdown = (
            "[diagram](architecture/pakkeoversikt.mmd)\n\n"
            "```markdown\n"
            "[example](architecture/pakkeoversikt.mmd)\n"
            "```\n"
        )
        self.assertEqual(
            hooks.rewrite_markdown(markdown, "README.md"),
            "[diagram](architecture/pakkeoversikt.mmd.md)\n\n"
            "```markdown\n"
            "[example](architecture/pakkeoversikt.mmd)\n"
            "```\n",
        )

    def test_cli_handbook_links_stay_on_the_documentation_site(self):
        self.assertEqual(
            hooks.rewrite_link("cli-reference.md#org-info", "sf-project/docs/README.md"),
            "cli-reference.md#org-info",
        )
        self.assertEqual(
            hooks.rewrite_link("../SECURITY.md", "sf-project/docs/README.md"),
            "../SECURITY.md",
        )

    def test_links_to_cli_handbook_sources_open_generated_pages(self):
        self.assertEqual(
            hooks.rewrite_link(
                "../tools/salesforce-project-cli/docs/cli-reference.md#dependencies-refresh",
                "sf-project-kom-i-gang.md",
            ),
            "sf-project/docs/cli-reference.md#dependencies-refresh",
        )
        self.assertEqual(
            hooks.rewrite_link(
                "../../tools/salesforce-project-cli/docs/cli-reference.md",
                "development/README.md",
            ),
            "../sf-project/docs/cli-reference.md",
        )

    def test_cli_source_and_repository_links_point_to_github(self):
        self.assertEqual(
            hooks.rewrite_link("src/index.ts#L1", "sf-project/README.md"),
            "https://github.com/navikt/crm-arbeidsforhold/blob/main/"
            "tools/salesforce-project-cli/src/index.ts#L1",
        )
        self.assertEqual(
            hooks.rewrite_link("../../../bin/README.md", "sf-project/docs/configuration.md"),
            "https://github.com/navikt/crm-arbeidsforhold/blob/main/bin/README.md",
        )

    def test_cli_handbook_pages_are_generated_from_their_sources(self):
        config = load_config(config_file=str(hooks.ROOT / "mkdocs.yml"))
        config.plugins._current_plugin = None
        files = hooks.on_files(Files([]), config)
        paths = {file.src_uri for file in files}
        self.assertIn("sf-project/README.md", paths)
        self.assertIn("sf-project/SECURITY.md", paths)
        for source in (hooks.ROOT / "tools/salesforce-project-cli/docs").rglob("*.md"):
            relative = source.relative_to(hooks.ROOT / "tools/salesforce-project-cli/docs")
            self.assertIn(f"sf-project/docs/{relative.as_posix()}", paths)


if __name__ == "__main__":
    unittest.main()
