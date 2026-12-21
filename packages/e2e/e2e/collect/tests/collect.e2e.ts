import { test as base } from "e2e";
import { withAppduct, type AppductPlatform } from "@appduct/e2e";

const platforms = process.env.APPDUCT_PLATFORMS?.split(",") as AppductPlatform[] | undefined;
const test = withAppduct(base, { platforms });

test("uses appduct", async ({ appduct }) => {
  await appduct.tools();
});

test("uses only the agent", async ({ agent }) => {
  await agent.act("list the tools");
});
