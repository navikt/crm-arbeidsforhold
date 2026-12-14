# sf-project development

- Follow [the terminal output contract](docs/terminal-output.md) for all CLI commands, help, errors, and machine output, including direct writes outside the event renderer.
- Use the CLI Guidelines and Salesforce CLI as design references as described in that contract. Preserve safety, existing machine contracts, and clearly documented intentional differences.
- For output changes, test applicable plain, color, JSON, empty, dry-run, and failure cases through the public CLI or event-renderer seam. Update the output catalogue and relevant command documentation.
- Use synthetic fixtures and fake runners for presentation checks. Never access a real org merely to produce examples.
