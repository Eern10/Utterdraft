# Prompts

Sources/Productivity.swift contains the on-device rewrite, summarize, translate and format instructions. Billing/edit.mjs implements hosted edit instructions. Each returns a proposal to the client. Billing/cloud.mjs owns the optional dictation refinement prompt. Agent Command uses the device model solely to extract a literal search phrase, validated by CommandPlan. Local typed tool code controls the source and destination. Source text is never interpreted as a tool request.
