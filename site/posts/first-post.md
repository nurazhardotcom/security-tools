Title: Hello Clojure!
Date: 2026-05-31
Tags: clojure, babashka, automation
Description: Welcome to my Clojure automation journal, hosted natively using Babashka and Quickblog.

---

```mermaid
flowchart TD
  clojure["Clojure"]
  babashka["Babashka"]
  input["Input"]
  automation["Automation"]
  hello["Hello"]
  clojure --> babashka
  babashka --> automation
  hello --> input
  input -->|loop| clojure
  automation -->|deliver| hello
```


Welcome to my new digital garden dedicated to **Clojure, Babashka, Lisp, and developer workflow automation**.

I built this blog using **[Quickblog](https://github.com/borkdude/quickblog)**—a lightweight static site generator powered by **[Babashka](https://babashka.org/)**. It allows me to write posts in plain Markdown and compile them into lightning-fast, static HTML with zero overhead.

## Why Clojure & Babashka?

In an engineering landscape increasingly dominated by complex build pipelines and massive toolchains, **Clojure** offers a breath of fresh air:
*   **REPL-Driven Development:** Immediate feedback and interactive coding.
*   **Data as Code:** Structural elegance and powerful macro systems.
*   **Babashka:** Brings Clojure's expressive power to shell scripting, replacing heavy bash scripts with fast-starting, native Clojure binaries.

Over the coming weeks, I will be sharing my automation scripts, system configurations, and architectural musings as I continue to design my ultimate developer workflow.

Stay tuned!
