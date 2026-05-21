# Terteform — Security Model

This document describes how Terteform thinks about securing the AI agent workbench, what threat vectors are known and accepted, what is actively mitigated, and what the roadmap looks like for tightening things further. It is intended to be readable by developers, IT security, and anyone evaluating whether this tooling fits their risk appetite.

- [The Basic Idea](#the-basic-idea)
- [What the Container Buys Us](#what-the-container-buys-us)
- [LLM Provider Trust](#llm-provider-trust)
- [The Bash Tool Problem](#the-bash-tool-problem)
- [Pi.dev vs. Copilot-Style Assistants — and What Terteform Protects Against](#pidev-vs-copilot-style-assistants--and-what-terteform-protects-against)
- [Compatibility with Other LLM Harnesses](#compatibility-with-other-llm-harnesses)
- [Cross-Project Knowledge: MCP and KCP](#cross-project-knowledge-mcp-and-kcp)
- [What IT Security Should Look At](#what-it-security-should-look-at)
- [Known Limitations and Accepted Risks](#known-limitations-and-accepted-risks)
- [This Is a Starting Point](#this-is-a-starting-point)

---

## The Basic Idea

An LLM-powered coding agent is a powerful but not fully trusted process. It executes code, reads and writes files, and makes network requests — often autonomously, in a tight loop. The goal of Terteform is not to make the agent fully safe (that is not achievable today), but to **minimise the blast radius** of mistakes, prompt injections, and misbehaving models, while keeping developer friction low enough that people actually use it.

We treat this as a layered problem. No single control is sufficient. Several weak controls in combination produce a meaningfully better posture than running the agent natively on a developer's laptop.

---

## What the Container Buys Us

### Filesystem isolation

The agent runs inside a Docker container. The only directory bind-mounted from the host is the project the developer is actively working on. The agent cannot see the rest of the developer's filesystem — no `~/.ssh`, no other projects, no credentials outside of the ones explicitly passed in via `.env`.

This is imperfect: the agent has full read/write access to everything below the directory it was started from. A rogue or prompt-injected agent could delete or corrupt the working project. However:

- **Standard git workflows are the primary recovery mechanism.** The project is a git repository. Uncommitted changes can be lost; committed history cannot. Developers are expected to commit frequently.
- The damage is scoped to one project at a time, not the whole machine.

The bind-mount is intentionally narrow. If you start `terte` from `~/code/my-project`, the agent sees `/workspace` which is `my-project` — nothing above it.

### Network egress control

All outbound HTTP/HTTPS traffic from the container is routed through a Squid proxy running in enforce mode. Only domains listed in `docker/squid/whitelist.txt` are reachable. Everything else is blocked at the proxy.

This addresses a concrete prompt-injection scenario: a malicious comment in a file the agent reads instructs it to exfiltrate code or credentials to an attacker-controlled server. If that domain is not on the whitelist, the request fails.

The whitelist is a deliberate organisational decision. It should be reviewed and tightened over time, not grown indefinitely. The discovery workflow (`make proxy-audit` → `make proxy-domains` → edit whitelist → `make proxy-enforce`) exists precisely to make that process repeatable.

The network is also where we can observe what the agent is actually doing. The proxy logs are a useful audit trail.

---

## LLM Provider Trust

### Cloud providers

The current production configuration uses Azure OpenAI. This is a deliberate choice: we only want inference to happen via LLM providers that have been vetted by the organisation. The API key is passed into the container via `.env` and is never committed to git.

The whitelist must include the Azure OpenAI endpoint. No other inference endpoints are permitted in enforce mode by default.

### Local LLMs for development and testing

Developers can run local LLM servers on their Mac (`llama.cpp`, `mlx-lm`) and expose them to the container on specific ports via `host.docker.internal:<port>`. These ports are explicitly listed in the container configuration and bypass the Squid proxy (traffic to `host.docker.internal` goes directly to the Mac, not through egress).

This is intentional and visible. A developer choosing to test with a local model is making a conscious decision, using a specific named port. It is not hidden routing. IT security can see the permitted ports in the container launch configuration at a glance.

Local LLMs are appropriate for development, testing, and chat. Production workloads are expected to use the cloud provider.

---

## The Bash Tool Problem

This is the most significant unresolved risk.

AI coding agents like pi have a bash tool — the ability to run arbitrary shell commands inside the container. This is also what makes them useful: they can install dependencies, run tests, build projects, grep codebases. Restricting it significantly degrades capability.

However, a prompt-injected or misbehaving agent with bash access can:
- Delete files it has access to
- Exfiltrate data to permitted domains (e.g. a package registry it is allowed to reach)
- Install unexpected software inside the container
- Make changes that are hard to audit

**Current posture:** the bash tool is unrestricted inside the container. We accept this for now.

**Intended direction:**
- Restrict or sandbox the bash tool at the agent harness level as tooling matures
- Allowlist specific commands or working directories where possible
- Ensure the container image is minimal (no unnecessary tools pre-installed)
- Consider read-only filesystem for everything except `/workspace` and the persistent home volume

---

## Compatibility with Other LLM Harnesses

Terteform is intentionally not tied to pi. The container is a general-purpose, isolated environment with controlled egress. Other LLM harnesses — Claude Code, GitHub Copilot CLI, Cursor's agent mode, or any tool that can run inside a shell — can be run inside a Terteform container with the same security controls.

The whitelist may need adjusting per harness (different harnesses call different endpoints), but the network control layer is harness-agnostic. This makes Terteform a useful primitive for any team that wants a consistent, auditable security boundary around LLM tooling regardless of which model or harness they are evaluating.

---

## Cross-Project Knowledge: MCP and KCP

There is a recognised need for the agent to have knowledge that spans projects — organisational conventions, shared libraries, architectural decisions, team norms. Packaging this knowledge into every project is not scalable.

The intended approach is a **Knowledge Context Protocol (KCP) server running as an MCP (Model Context Protocol) server outside the container**, accessible to the agent via `host.docker.internal` on a specific port. This allows:

- Organisational knowledge to be maintained centrally and versioned independently
- The agent to query it without that knowledge being embedded in any project repository
- The knowledge source to be audited and controlled separately from the agent or the project

This is on the roadmap. The current container configuration has the plumbing for `host.docker.internal` access already in place. Adding a KCP/MCP server is a matter of running it on the Mac and permitting the relevant port. No changes to the egress whitelist are needed (traffic stays on the host, not the internet).

---

## What IT Security Should Look At

If you are evaluating this setup, the key artefacts are:

| Artefact | What it controls |
|----------|-----------------|
| `docker/squid/whitelist.txt` | All permitted outbound domains |
| `docker/squid/squid.conf` | Proxy enforce-mode configuration |
| `docker/squid/compose.yml` | How the proxy and network are defined |
| `docker/terte` | How containers are created — mounts, env vars, network attachment |
| `docker/Dockerfile` | What is installed in the agent container |
| `.env.example` | What credentials are passed in and what is expected |

The proxy logs (`make proxy-logs`) give a live and historical view of what the agent is contacting.

---

## Known Limitations and Accepted Risks

| Risk | Severity | Mitigation | Status |
|------|----------|-----------|--------|
| Agent deletes/corrupts project files | Medium | Git history; scoped bind-mount | Accepted |
| Prompt injection → exfiltration to whitelisted domain | Medium | Minimise whitelist; audit logs | Partial |
| Bash tool abuse inside container | High | Container isolation limits scope | Accepted, roadmap item |
| Container escape to host | High | Depends on container runtime security | Accepted, not mitigated |
| LLM provider sends data to third parties | Medium | Use vetted providers (Azure); review ToS | Accepted |
| Local LLM used in production | Low | Explicit port config; not the default | Accepted |
| Credentials in `.env` readable inside container | Low | Scoped to session; not committed to git | Accepted |

---

## Pi.dev vs. Copilot-Style Assistants — and What Terteform Protects Against

It is worth being explicit about the roles of the different pieces, because they are easy to conflate.

**Pi.dev** is the AI coding agent — the pie inside the tin. It is analogous to GitHub Copilot, Claude Code, Cursor's agent mode, or the JetBrains AI plugin. It holds a conversation with an LLM, has access to a bash tool, reads and writes files, and runs autonomously. It is the part that could go wrong.

**Terteform** is the Docker environment — the tin. Its job is to contain and constrain pi.dev (or any other agent harness you put inside it). Terteform does not trust pi.dev. Terteform exists specifically to limit the damage pi.dev and its LLM can do if they misbehave, are misconfigured, or are manipulated via prompt injection.

### How pi.dev differs from Copilot in practice

Copilot-style tools integrated into an IDE typically ask the developer to approve each individual action — each file write, each terminal command, each tool call. The intent is to keep the human in the loop. The reality, for anyone who has used such a tool on a non-trivial task, is a stream of confirmation dialogs that rapidly becomes noise. The developer clicks skip, skip, skip — not because they are being careless, but because the granularity of the interruptions does not match how developers actually think about quality.

Developers do not want to QA each individual action. They want to QA a coherent unit of work — a diff, a commit, a pull request. The interrupt-per-action model inverts this and produces worse outcomes: more fatigue, less genuine review, and a false sense that oversight is happening when it largely is not.

Pi.dev takes a different position. The agent runs autonomously and the developer reviews the result — the actual changes on disk, via `git diff` — when the task is done. This matches how developers already think about reviewing work and is a more honest model for how oversight actually happens.

This is precisely why Terteform matters: the more autonomously an agent runs, the more important it is that the environment it runs in has real constraints — not just a confirmation dialog that gets skipped.

### Sensitive data and shared resources

This is a liability neither approach fully solves, and it applies to pi.dev, Copilot, Cursor, and every other tool that sends context to a remote LLM.

A developer working against shared test environments, staging databases, production-like data sources, or any resource containing user-identifiable or otherwise sensitive data is in a position where the agent may read that data as a side effect of normal operation — reading config files, inspecting query results, tailing logs. Once that data enters the LLM's context window it has been sent to a third-party inference provider. Whether that constitutes a data breach under applicable regulation depends on the data classification and the provider's data processing agreement, but it is at minimum a liability and in many jurisdictions likely not acceptable.

Terteform does not make this worse, but it does not make it better either. The container does not inspect or filter what pi.dev reads before sending it upstream. The egress whitelist controls *where* traffic goes, not *what* it contains.

### What we can and cannot do

As the developers of this tooling, we cannot sanction use against sensitive or regulated data sources, and we have no technical means to prevent it. A developer can point pi.dev at whatever is mounted in the workspace.

What we can do is be honest that this risk exists, make it visible, and argue that **developer awareness and good hygiene are more effective controls than blanket prohibition**. Outright banning LLM tooling tends to push usage underground, where it happens anyway but without any of the guardrails described in this document. A developer running pi.dev inside Terteform — with a known-good egress whitelist, a vetted LLM provider, and no sensitive data in scope — is in a meaningfully better position than one copy-pasting code into a public chat interface.

The appropriate organisational response is:
- Clear guidelines on what data classifications are permissible in an LLM context window
- An expectation that developers do not run agents against production data sources or credential stores without explicit review
- Recognition that developers will use these tools regardless, and that meeting them with practical guidance produces better outcomes than saying no at every turn

This is not a solved problem. It is a known liability that the industry has not yet developed adequate tooling for, and we think it is important to name it plainly rather than omit it from a document intended for security review.

---

## This Is a Starting Point

We are not claiming this is a solved problem. We are claiming this is **better than running the agent directly on a developer's laptop** with no controls, and that it provides **a clear, auditable surface** that can be improved over time without disrupting developer workflows.

The controls described here are the first layer. They are cheap to apply, easy to understand, and do not require infrastructure changes or policy enforcement beyond a developer following setup instructions. That is a deliberate design constraint — security that is too hard to use gets bypassed.

As the threat model becomes clearer from operational experience, controls will be tightened. Contributions and challenge to the threat model above are welcome.
