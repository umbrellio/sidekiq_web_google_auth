# frozen_string_literal: true

# Idea taken from https://github.com/mperham/sidekiq/issues/2460#issuecomment-125694743
module SidekiqWebGoogleAuth
  class Extension
    class << self
      attr_accessor :authorized_emails, :authorized_emails_domains

      def valid_email?(email)
        authorized_emails.empty? || authorized_emails.include?(email)
      end

      def valid_email_domain?(email)
        authorized_emails_domains.empty? || authorized_emails_domains.include?(email[/(?<=@).+/])
      end

      def registered(app)
        register_sign_in_pages(app)

        app.get "/auth/oauth/callback" do
          auth = request.env["omniauth.auth"]
          ext = SidekiqWebGoogleAuth::Extension

          if auth && ext.valid_email?(auth.info.email) && ext.valid_email_domain?(auth.info.email)
            session[:authenticated] = true
            redirect(root_path)
          else
            details = auth&.info || "missing OAuth credentials"
            OmniAuth.logger.warn(
              "Someone unauthorized is trying to gain access to Sidekiq: #{details}",
            )
            redirect("#{root_path}auth/page")
          end
        end

        app.get "/logout" do
          session.clear
          redirect("#{root_path}auth/signed_out")
        end
      end

      private

      def register_sign_in_pages(app)
        app.get "/auth/page" do
          "Access denied. <a href='#{root_path}auth/oauth?prompt=select_account'>" \
            "Sign in with another Google account</a>."
        end

        app.get "/auth/signed_out" do
          "You have signed out. <a href='#{root_path}auth/oauth?prompt=select_account'>" \
            "Sign in again</a>."
        end

        app.get "/auth/failure" do
          message = request.params["message"].to_s
          message = message.match?(/\A\w{1,64}\z/) ? " #{message}" : ""
          "Google sign-in failed.#{message} <a href='#{root_path}auth/oauth'>Try again</a>."
        end
      end
    end
  end
end
