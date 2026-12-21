// A config with only the engines in PLATFORMS, for checking which `withAppduct` calls e2e collects.
import type { E2EConfig } from "e2e";
import { mobile } from "@e2e-dev/mobile";
import { web } from "@e2e-dev/web";

const targets = {
  web: { name: "web", engine: web(), app: { url: "http://localhost:5199" } },
  ios: { name: "ios", engine: mobile({ platform: "ios" }), app: { bundleId: "com.example.app" } },
};

export default {
  targets: process.env.PLATFORMS!.split(",").map((platform) => targets[platform as keyof typeof targets]),
} satisfies E2EConfig;
