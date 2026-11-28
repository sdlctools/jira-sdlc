// JSW-34 live check: a scratch file for the merge screen's editor. Deleted after the check.
export const greeting = "hello, and welcome";

// How a request is retried.
export const retries = 3;
export const backoffMs = 250;
export const timeoutMs = 30000;
export const maxBackoffMs = 4000;
export const jitter = true;

export function farewell(name: string): string {
  return `goodbye, ${name}, see you soon`;
}

export const logLevel = "info";
export const region = "eu-west-1";
export const colour = "blue";
