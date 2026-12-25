import http from "k6/http";
import { check, sleep } from "k6";

const image = open(__ENV.IMAGE, "b");

// 6 users stay below the in-flight limit of 8 for each client
export const options = {
  vus: Number(__ENV.VUS || 6),
  duration: __ENV.DURATION || "3m",
  // Only for Let's Encrypt staging certificates
  insecureSkipTLSVerify: __ENV.INSECURE === "true",
  thresholds: { checks: ["rate>0.99"] },
};

export default function () {
  const res = http.post(`https://${__ENV.HOST}/predict`, {
    file: http.file(image, "forged.jpg", "image/jpeg"),
  });
  check(res, {
    "status is 200": (r) => r.status === 200,
    "label is forged": (r) => r.status === 200 && r.json("label") === "forged",
  });
  sleep(Number(__ENV.THINK || 0));
}
