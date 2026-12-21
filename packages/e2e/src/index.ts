/**
 * `@appduct/e2e`: Appduct in e2e (https://github.com/e2e-inc/e2e) tests. `withAppduct(test)`
 * gives every test an `appduct` fixture that calls the app's tools, and `appductTools()` gives
 * e2e's agent the same reach.
 *
 * ```ts
 * import { test as base } from "e2e";
 * import { withAppduct } from "@appduct/e2e";
 *
 * const test = withAppduct(base);
 *
 * test("checks out", async ({ app, appduct, agent }) => {
 *   await app.open();
 *   await appduct.call("seed_cart", { sku: "SHIRT" });
 *   await agent.act("check out");
 *   expect(await appduct.call("order_status")).toEqual({ status: "paid" });
 * });
 * ```
 */
import type { TestAPI, TestFixtures, TestHookFn } from "e2e";

import { offerToAgent } from "./agent-tools.js";
import { appductDaemon } from "./daemon.js";
import { pairWith, type PairingBrowser, type PairingDevice, type PairingTarget } from "./pairing.js";
import { createSessions, type Appduct, type Clock } from "./session.js";

export { appductTools } from "./agent-tools.js";
export type { Appduct, EventWait } from "./session.js";

const clock: Clock = {
  now: () => Date.now(),
  sleep: (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
};

/** One per worker process, shared by every `withAppduct` test in it. */
const sessions = createSessions(clock);

/** What the `appduct` fixture reads. An engine's fixture is undefined when the target runs on another engine. */
type EngineFixtures = Pick<TestFixtures, "platform"> & { readonly browser?: PairingBrowser; readonly device?: PairingDevice };

/** The target's own fixture for its platform. Reads no other engine's: before 0.24 e2e throws on one the target lacks. */
const targetOf = (fixtures: EngineFixtures): PairingTarget => {
  const { platform } = fixtures;
  if (platform !== "web" && platform !== "ios" && platform !== "android") {
    throw new Error(`Appduct pairs with web, iOS and Android targets, not "${platform}".`);
  }
  if (platform === "web") {
    const { browser } = fixtures;
    if (browser) return { platform, browser };
  } else {
    const { device } = fixtures;
    if (device) return { platform, device };
  }
  throw new Error(
    `withAppduct is not set up for ${platform}. Pass every platform in your e2e config, as in withAppduct(test, { platforms: ["web", "ios"] }).`,
  );
};

/** A platform `withAppduct` can connect to. */
export type AppductPlatform = PairingTarget["platform"];

export type WithAppductOptions = {
  /**
   * The platforms of the targets in `e2e.config.ts`. e2e 0.24 and newer reject a fixture that uses
   * an engine the config does not have, so a config with a web target must list `"web"`. Older
   * versions ignore it. Default: `["ios", "android"]`.
   */
  platforms?: readonly AppductPlatform[];
};

/** Any e2e `test`, seen through a member whose type carries all its fixtures in every supported e2e version. */
type BaseTest<Fixtures> = { beforeEach(fn: TestHookFn<Fixtures>): void };

type Use = (session: Appduct) => Promise<void>;

const provide = async (fixtures: EngineFixtures, use: Use): Promise<void> => {
  const session = sessions.forTest(() => pairWith(targetOf(fixtures), appductDaemon, clock));
  const withdraw = offerToAgent(session);
  try {
    await use(session);
  } finally {
    withdraw();
  }
};

/**
 * The fixture for e2e 0.24 and newer, which reads the names a function destructures from its source
 * and sets up only those. That is why each combination of engines is written out.
 */
const namedFixture = (platforms: readonly AppductPlatform[]) => {
  const web = platforms.includes("web");
  const mobile = platforms.some((platform) => platform !== "web");
  if (web && mobile) {
    return async ({ platform, browser, device }: EngineFixtures, use: Use) => provide({ platform, browser, device }, use);
  }
  if (web) return async ({ platform, browser }: EngineFixtures, use: Use) => provide({ platform, browser }, use);
  return async ({ platform, device }: EngineFixtures, use: Use) => provide({ platform, device }, use);
};

/** Names `appduct`, so a test that uses only `agent` still has a session for the agent's tools. */
const agentWithSession = async (
  { agent, appduct: _session }: TestFixtures & { appduct: Appduct },
  use: (agent: TestFixtures["agent"]) => Promise<void>,
): Promise<void> => use(agent);

/**
 * Adds an `appduct` fixture to `base`: the app's Appduct session, connected on first use and kept
 * for the next test while the app stays connected. `base` is
 * e2e's `test`, an engine's typed `test`, or one you already extended.
 */
export const withAppduct = <Fixtures extends TestFixtures>(
  base: BaseTest<Fixtures>,
  { platforms = ["ios", "android"] }: WithAppductOptions = {},
): TestAPI<Fixtures & { appduct: Appduct }> => {
  // e2e's definition types differ between versions and cannot describe a generic `Fixtures`.
  const e2eTest = base as unknown as { extend(fixtures: object): TestAPI<Fixtures & { appduct: Appduct }> };
  try {
    // Before 0.24 e2e passes every fixture and sets up `appduct` for every test.
    return e2eTest.extend({ appduct: (fixtures: EngineFixtures, use: Use) => provide(fixtures, use) });
  } catch {
    // Newer versions refuse a function that does not destructure. Any other problem fails again here.
    return e2eTest.extend({ appduct: namedFixture(platforms), agent: agentWithSession });
  }
};
