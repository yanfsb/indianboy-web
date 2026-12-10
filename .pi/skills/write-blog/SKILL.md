---
name: write-blog
description: Writes and edits technical blog posts in Yan's conversational engineering voice, with anonymization and a publication checklist. Use for articles intended for indianboy.sh.
compatibility: Pi coding agent
---

# Write Blog

## Voice

- Write as a working engineer explaining what was learned.
- Prefer concrete incidents, tradeoffs, code, and measurements over slogans.
- Use short sections and direct language.
- Explain why a decision was made, including rejected alternatives.
- Avoid marketing language, generic introductions, and inflated claims.

## Privacy

Remove company names, customer information, private repository details, tokens,
hostnames, internal URLs, and identifying incident data. Replace sensitive values
with realistic neutral examples.

## Structure

1. Problem and context.
2. Constraints and failed approaches.
3. Implementation or investigation.
4. Results and tradeoffs.
5. Reusable lessons.

Before publication, verify technical claims, commands, code, links, attribution,
anonymization, title, description, and formatting.
