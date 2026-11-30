# SidekiqWebGoogleAuth
[![Build Status](https://travis-ci.org/umbrellio/sidekiq_web_google_auth.svg?branch=master)](https://travis-ci.org/umbrellio/sidekiq_web_google_auth)
[![Coverage Status](https://coveralls.io/repos/github/umbrellio/sidekiq_web_google_auth/badge.svg?branch=master)](https://coveralls.io/github/umbrellio/sidekiq_web_google_auth?branch=master)
[![Gem Version](https://badge.fury.io/rb/sidekiq_web_google_auth.svg)](https://badge.fury.io/rb/sidekiq_web_google_auth)

Google OAuth for Sidekiq::Web

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'sidekiq_web_google_auth'
```

And then execute:

    $ bundle install

Or install it yourself as:

    $ gem install sidekiq_web_google_auth

## Usage

Initialize builder:

```ruby
SidekiqWebGoogleAuth.setup!(
  client_id: "example_client_id", # Google OAuth client ID
  client_secret: "example_client_secret", # Google OAuth secret
  # You must provide at least one of: authorized_emails, authorized_emails_domains
  authorized_emails: %w[test@mail.com], # List of authorized emails
  authorized_emails_domains: %w[mail.com], # List of authorized emails domains
)
```

Unauthenticated visitors go directly to Google. Only page loads are sent to Google; background requests from a signed-out tab, such as the dashboard's polling, get a `401` instead. By default, Google shows the account picker (`prompt: "select_account"`). If the selected account is denied, the access-denied page links back to Google so visitors can choose another account. Logging out lands on a signed-out page instead of redirecting straight back to Google. The links on the access-denied and signed-out pages always show the account picker, even with `prompt: nil`.

Pass additional `omniauth-google-oauth2` options as keywords to `setup!`. For example, add `hd: "example.com", prompt: "consent select_account"` to hint at a hosted domain and request both consent and account selection. Pass `prompt: nil` to omit the configured prompt and let Google use its default sign-in behavior. The provider name is always `oauth`, even if you pass `name:`.

## Releasing

Bump `spec.version` in the gemspec, run `bundle install` so `Gemfile.lock` records the new version, and merge both to `master`. The Release workflow then pushes the gem to RubyGems and creates a GitHub release tagged `v<version>`; a version that already has a release is skipped, and a version already on RubyGems only gets its GitHub release.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/umbrellio/sidekiq_web_google_auth.


## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Authors

Team Umbrellio

---

<a href="https://github.com/umbrellio/">
<img style="float: left;" src="https://umbrellio.github.io/Umbrellio/supported_by_umbrellio.svg" alt="Supported by Umbrellio" width="439" height="72">
</a>
