---
title: "Put Sugar on Your Concrete"
description: "If you can't stop a scraper from eating your work, what happens when you poison the mix?"
publishedAt: "2026-12-21"
tags: ["ai", "data-poisoning", "anthropic", "opinion"]
author: "Yan Fernandes"
summary: "If you can't stop a scraper from eating your work, what happens when you poison the mix?"
---

# Put Sugar on Your Concrete

You can't stop crawlers from scraping the web. `robots.txt` is a polite sign on an unlocked door.

So some people stopped trying to lock the door. They started putting sugar in the concrete.

If you can't stop a scraper from eating your work, what happens when you make the mix sick?

## Sugar

There's a story from the Second World War. Workers building German bunkers poured sugar into the concrete. [[note:  And the story might not be true at all. A Danish concrete expert answering a reader in 2017 called it likely a tall tale LOL ([Ingeniøren](https://ing.dk/artikel/spoerg-scientariet-5-maj-saboterede-man-under-krigen-betonbunkerne-med-sukker)). A book on the Atlantic Wall says forced laborers did sabotage the mix with sugar supplied by partisans. I couldn't find a primary record.]]

You don't need much. Sugar at about 0.1% of the weight of the cement delays the start of hardening by one or two days.

At about 0.2%, by about a week. [[note: Same [Ingeniøren](https://ing.dk/artikel/spoerg-scientariet-5-maj-saboterede-man-under-krigen-betonbunkerne-med-sukker) answer. The expert also says the concrete catches up later, so a small dose only slows it down. Other sources disagree on how bad a bigger dose is. I haven't settled that.]]

The mix looks normal when you pour it. You only find out later that the concrete is poisoned.

## The same trick

Training a big model is pouring concrete at industrial scale.
Scrape everything, mix it together, spend months and a lot of money.

Poisoning flips the cost. You don't need to corrupt half the internet.

Nightshade, from a team at the University of Chicago, can take over a prompt in Stable Diffusion XL with fewer than 100 poisoned images.

The poisoned images look like the originals to a human. Ask for a dog, get a cat. [[note: [Nightshade, arXiv 2310.13828](https://arxiv.org/abs/2310.13828). One attack, turning "car" into "cow", had a high chance of working with only 50 optimized samples.]]

Then there are tarpits. Nepenthes traps crawlers that ignore `robots.txt` in an endless maze of fake pages, and can feed them gibberish. [[note: [Ars Technica, January 28, 2025](https://arstechnica.com/tech-policy/2025/01/ai-haters-build-tarpits-to-trap-and-trick-ai-scrapers-that-ignore-robots-txt/). The same piece says ClaudeBot, Anthropic's crawler, was accused of hitting sites a million or more times a day.]]

And text. Anthropic found, with the UK AI Security Institute and the Alan Turing Institute, that as few as 250 poisoned documents can plant a backdoor in a language model, whatever the model size.

> [A small number of samples can poison LLMs, October 9, 2025](https://www.anthropic.com/research/small-samples-poison). In their setup, 250 documents were about 0.00016% of the training tokens. 100 weren't enough to reliably backdoor the models. Yes, Anthropic published this.

Nobody notices until the model is already trained. Like the sugar.

## Your data, their rules

This is where I get annoyed at Anthropic.

Anthropic trains Claude on what people write to it, unless you opt out. [[note: The change came with the [consumer terms update of August 28, 2025](https://www.anthropic.com/news/updates-to-our-consumer-terms). It covers Free, Pro and Max, including Claude Code on those plans. If you allowed training, retention went up to five years. If not, it stayed at 30 days. The [privacy policy effective December 10, 2026](https://www.anthropic.com/legal/privacy) still says they may use your inputs and outputs to train, "unless you opt out". It also lists "publicly available information via the Internet" as training data.]]

And on December 18, Anthropic said that starting with its next Opus model, it will block research on pretraining. Training data, tokenizers, architectures, optimizers, scaling. Their own internal research models don't have those limits.

Sam McCandlish, [Expanding our safeguards on AI research](https://www.anthropic.com/news/expanding-safeguards-ai-research), December 18, 2026. He says it's for safety, but latter on says _"I understand the suspicion, but we place these limits on released models for safety, and they come with commercial costs: they stop us from serving use cases that customers value."_ .

So they take the web, and they take your chats, and they build the model.
Then they tell everyone else they can't use that model to study how models get built (for ""safety"").

## What I don't know

Labs aren't dumb. They filter, they dedupe, they lean on data they trust, and they make synthetic data. Pouring sugar in the mix doesn't mean the wall falls.

There's another catch. If everyone puts sugar in the open web, the open web gets worse for people too. Or the labs stop scraping and license clean data from the big platforms. Then the web gets more closed, not less.

I don't know if poisoning works at the scale that matters. I know the asymmetry is real on paper. And I know who gets to decide what happens to the data.

## So

Put sugar in your concrete. But don't expect it to stop the wall from going up. And don't expect it to make the wall come down.
But at least you can make it taste bad for the people who built it, own scrapers, and run the labs.
And maybe that will make them think twice about what they do with your data.
