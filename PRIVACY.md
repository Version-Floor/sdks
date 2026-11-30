# Privacy and store disclosures

This text is guidance on the behavior of the SDKs, not legal advice. The declaration in a store listing or privacy notice stays the app publisher's. The hosted service is governed by the Terms (https://example.invalid/terms, placeholder URL).

## What a check sends

- The request parameters of the decision API: platform, version, build, locale and `os_version`.
- The header `X-VersionFloor-SDK: <sdk>/<version>`.
- What any HTTP request reveals: the IP address and the default `User-Agent` of the platform HTTP stack. The SDK neither sets nor changes the `User-Agent`.

## What the server keeps

- Platform, version, build, locale, SDK name and version, in an analytics data point without IP address or identifier, then in daily aggregates. Retention: 3 months in the analytics store, 90 days aggregated.
- The IP address and `User-Agent` are processed in memory by Cloudflare's network and by the decision Worker (the IP as a rate limiter key). Our code writes neither to logs, analytics, KV or the database. What Cloudflare's network and WAF keep about a request is not established.
- `os_version` is neither evaluated, stored nor logged in V1.

## What the SDK stores on the device

The last decision record (request key, last response, fetch time) and the soft update dismissals. `reset()` removes them.

## ePrivacy note

The check call and the stored decision record fall under Article 5(3) of the ePrivacy Directive on the publisher's side (EDPB Guidelines 2/2023). That the "strictly necessary" exemption covers them is plausible and not established. Publishers decide with their own counsel.

## Per SDK

| SDK | Default `User-Agent` (captured) | Privacy manifest status |
| --- | --- | --- |
| Flutter | todo | todo |
| React Native | todo | todo |
| iOS | todo | todo |
| Android | todo | todo |

## App Store privacy labels

To be written in TASK-067.

## Google Play Data safety

To be written in TASK-070.
