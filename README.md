# nudge

[![CI Status](https://img.shields.io/travis/bromeostasis/nudge.svg?style=flat)](https://travis-ci.org/bromeostasis/nudge)
[![Version](https://img.shields.io/cocoapods/v/nudge.svg?style=flat)](https://cocoapods.org/pods/nudge)
[![License](https://img.shields.io/cocoapods/l/nudge.svg?style=flat)](https://cocoapods.org/pods/nudge)
[![Platform](https://img.shields.io/cocoapods/p/nudge.svg?style=flat)](https://cocoapods.org/pods/nudge)

## nudge-ios developer setup

To propertly develop on the nudge-ios repository, you first need to unencrypt the secret values used for development. You can do that by following these steps:

1. Obtain the password from support@larky.com
1. Export the `SWIFT_LOCAL_PASSWORD`, `SWIFT_DEV_PASSWORD`, and `SWIFT_STAGING_PASSWORD`  environment variables or add them to your `.bash_profile` or similar
1. Run the `. bin/manage_secrets.sh decrypt <environment>` script from the base of the repository. If you don't know what you want your environment to be, `dev` is a good choice!
1. You should see a `Config.swift` file that was created inside your `nudge/` directory!
1. `cd Example/` and `pod install`
1. Open `nudge.xcworkspace`. Clean the project and you should be able to run your project onto your device!


## Example

To run the example project, clone the repo, and run `pod install` from the Example directory first.

## Requirements

## Installation

nudge is available through [CocoaPods](http://cocoapods.org). First, install [Cocoapods](https://guides.cocoapods.org/using/getting-started.html). Then, to install nudge, follow these steps:

### Adding the nudge pod to your project

Please see our [iOS Integration Guide](https://larky.zendesk.com/hc/en-us/articles/1500003150982-nudge-Code-Library-for-iOS-Integration-Guide) in our Help Center (available to clients and partners)

