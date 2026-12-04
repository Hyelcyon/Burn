# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.1] - 2026-12-04

### Fixed
- Replace `@` path-alias `require` calls with native `script`-relative requires and package `src/` directly in `wally.toml` / `default.project.json`, resolving module resolution errors when installing Burn via Wally without a Darklua build step.
- Fix `Packet:send()` and `Packet:sendImmediate()` misclassifying single-argument struct payloads without an `.id` field as `{ Player }` recipient lists.
- Fix Luau Solver V2 type inference on `Burn.send`, `Burn.on`, `Burn.once`, `Burn.handleRequest`, `pkt:on`, `EnumItem` (concrete `Enum.*` item subtypes), and `Struct` payloads with `Optional` fields, while eliminating double casts (`:: unknown ::`) and `*Impl` wrappers.
- Add EOF bounds checking to `Cursor:skipType`.

### Changed
- Consolidate duplicated enqueue, flush, and channel-resolution paths across `OutgoingQueue`, `Channel`, `Bitfield`, and `Burn` root dispatchers.
- Remove per-packet closure allocations inside `OutgoingQueue` and `Client.invoke` `pcall` hot paths and remove wrapper closures in `Server.handleRequest`.
- Strip source comments and docblocks from `src/`.

## [0.2.0] - 2026-10-27

### Changed
- Introduce `InferType` type function and strict dispatcher overloads for Luau Solver V2 type inference.
- Replace coroutine wrappers with `task.spawn` resumption patterns across channels and dispatchers.
