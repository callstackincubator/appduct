import { execFile } from "node:child_process";
import { fileURLToPath } from "node:url";

import { test as e2e021Test } from "e2e-0.21";
import { describe, expect, it } from "vitest";

import { withAppduct } from "../index.js";

const cli = fileURLToPath(new URL("../../node_modules/.bin/e2e", import.meta.url));
const project = fileURLToPath(new URL("../../e2e/collect", import.meta.url));

/** Runs `e2e list` on a config with `platforms`, with `withAppduct` given `listed`; needs a build. */
const list = (platforms: string, listed?: string) =>
  new Promise<string>((resolve) => {
    const env: NodeJS.ProcessEnv = { ...process.env, PLATFORMS: platforms, E2E_TELEMETRY_DISABLED: "1" };
    if (listed) env.APPDUCT_PLATFORMS = listed;
    execFile(cli, ["list", "--config", "./e2e.config.ts"], { cwd: project, env }, (_error, stdout, stderr) => resolve(stdout + stderr));
  });

describe("withAppduct", () => {
  it.concurrent.each([
    ["ios", undefined],
    ["web", "web"],
    ["web,ios", "web,ios"],
  ])("lets e2e collect tests for %s targets", async (platforms, listed) => {
    const output = await list(platforms, listed);
    for (const platform of platforms.split(",")) {
      expect(output).toContain(`uses appduct [${platform}]`);
      expect(output).toContain(`uses only the agent [${platform}]`);
    }
  }, 30_000);

  it("extends the test of e2e 0.21, which refuses to redefine its own fixtures", () => {
    expect(() => withAppduct(e2e021Test as never)).not.toThrow();
  });
});
