# frozen_string_literal: true

require "uri"
require_relative "imap/version"

# See https://docs.ruby-lang.org/en/master/URI.html
module URI
  # Class that adds imap(s)-scheme to the standard URI-module.
  class IMAP < URI::Generic
    class Error < StandardError; end

    # @return [Integer]
    def port
      return @port if @port
      return 993 if tls?

      143
    end

    # Return mechanism of authentication (default `"plain"`).
    #
    # Only returns value when {URI::imap#userinfo} is provided and authentication is not `"none"`.
    #
    # Authentication can be provided via scheme (e.g. `"imap+login://..."`) or via
    # query-params (e.g. `"imap://foo.org?auth=cram-md5"`). The latter takes precedence when both are provided.
    # A provided value of `"none"` results in `nil`. Other values are returned as is.
    # @example
    #   # no userinfo
    #   URI("imap://foo.org").auth #=> nil
    #
    #   # "none"
    #   URI("imap+none://user@foo.org").auth #=> nil
    #
    #   # default value
    #   URI("imap://user@foo.org").auth #=> "plain"
    #
    #   # query takes precedence
    #   URI("imap+login://user@foo.org?auth=cram-md5").auth #=> "cram-md5"
    # @return [String, nil] mechanism of authentication or `nil`:
    # @return [nil] when there's no `userinfo`.
    # @return [nil] if 'auth via query' is `"none"`, e.g. `"imap://foo.org?auth=none"`.
    # @return [String] 'auth via query' when present.
    # @return [nil] if 'auth via scheme' is `"none"`, e.g. `"imap+none://foo.org"`.
    # @return [String] 'auth via scheme' when present, e.g. `"imap+login://foo.org"`.
    # @return [String] else `"plain"`
    def auth
      # net-imap: passing authtype without user/pw raises error
      return nil unless userinfo
      return nil if parsed_query["auth"] == "none"
      return parsed_query["auth"] if parsed_query.has_key?("auth")
      return nil if scheme_auth == "none"
      return scheme_auth if scheme_auth

      "plain"
    end

    # Decoded userinfo formatted as String, Array or Hash.
    #
    # **NOTE** not provided user or password result in `nil` (format: :array) or absent keys (format: :hash).
    #
    # @example no userinfo => `nil`
    #   URI("imap://foo.org").decoded_userinfo #=> nil
    #   URI("imap://foo.org").decoded_userinfo(format: :array) #=> nil
    #   URI("imap://foo.org").decoded_userinfo(format: :hash) #=> nil
    #
    # @example format `:array`
    #   # absent user/password is `nil`
    #   URI("imap://user@foo.org").decoded_userinfo(format: :array) #=> ["user", nil]
    #   URI("imap://:pw@foo.org").decoded_userinfo(format: :array) #=> [nil, "pw"]
    #   # decoded values
    #   URI("imap://user%40gmail.com:p%40ss@foo.org").decoded_userinfo(format: :array) #=> ["user@gmail.com", "p@ss"]
    #
    # @example format `:hash`
    #   # absent user/password is left out
    #   URI("imap://user%40gmail.com@foo.org").decoded_userinfo(format: :hash) #=> {user: "user@gmail.com"}
    #   URI("imap://:p%40ss@foo.org").decoded_userinfo(format: :hash) #=> {password: "p@ss"}
    #
    # @param format [Symbol] the format type, `:string` (default), `:array` or `:hash`.
    # @return [String, Array, Hash] Decoded userinfo formatted as String, Array or Hash.
    def decoded_userinfo(format: :string)
      return if userinfo.nil?

      case format
      when :string
        [decoded_user, decoded_password].join(":")
      when :array
        [string_presence(decoded_user), string_presence(decoded_password)]
      when :hash
        {
          user: string_presence(decoded_user),
          password: string_presence(decoded_password)
        }.delete_if { |_k, v| v.nil? }
      else
        raise ArgumentError,
          "Unknown format #{format.inspect}. Should be one of #{%i[string array hash].inspect}."
      end
    end

    # @return [Integer]
    def idle_timeout
      parsed_query["idle_timeout"]
    end

    # @return [Integer]
    def open_timeout
      parsed_query["open_timeout"]
    end

    # Whether or not to use `STARTTLS`.
    #
    # The possible return values (i.e. `:always`, `:auto` and `false`) map to what {https://github.com/ruby/net-imap net-imap} uses:
    # - `:always` use `STARTTLS` or disconnect when server does not support it.
    # - `:auto` use `STARTTLS` when supported, otherwise continue unencrypted.
    # - `false` don't use `STARTTLS`.
    #
    # @return [false] when `tls?`.
    # @return [:always, :auto, false] when query-key `starttls` is present, e.g. `"imap://foo.org?starttls=auto"`.
    # @return [false] when `host_local?` (the host is considered one for local development).
    # @return [false] when `insecure?` (i.e. `scheme` starts with `"imap+insecure"`).
    # @return [:always] otherwise.
    def starttls
      return false if tls?
      return parsed_query["starttls"] if parsed_query.has_key?("starttls")
      return false if host_local?
      return false if insecure?

      :always
    end

    # @return [Boolean] whether or not `scheme` starts with `"imaps"`.
    def tls
      !!scheme[/^imaps/]
    end
    alias_method :tls?, :tls

    # Whether or not the scheme indicates to skip STARTTLS.
    #
    # @see #starttls
    #
    # @example
    #   URI("imap+insecure://foo.org").insecure? #=> true
    #   # This is equivalent (though shorter and more descriptive) to
    #   URI("imap://foo.org?starttls=false")
    #
    #   # combine with authentication
    #   URI("imap+insecure+login://user:pw@foo.org").insecure? #=> true
    # @return [Boolean] whether `scheme` starts with `"imap+insecure"`.
    def insecure?
      scheme.start_with?("imap+insecure")
    end

    # Whether or not `host` is considered local.
    #
    # Hostnames that are considered local have certain defaults (i.e. port `25` and no `STARTTLS`).
    # @example
    #   # Point to mailcatcher (https://github.com/sj26/mailcatcher)
    #   URI("imap://127.0.0.1:1025").host_local? #=> true
    #
    #   URI("imap://localhost").host_local? #=> true
    # @return [Boolean] whether or not `host` is considered local.
    def host_local?
      %w[127.0.0.1 localhost].include?(host)
    end

    # `query` as Hash with values `starttls`, `idle_timeout` and `open_timeout` coerced.
    # @return [Hash] `query` parsed.
    def parsed_query
      @parsed_query ||= URI.decode_www_form(query.to_s).to_h
        .delete_if { |_k, v| !string_presence(v) }
        .tap do
        _1["idle_timeout"] &&= _1["idle_timeout"].to_i
        _1["open_timeout"] &&= _1["open_timeout"].to_i
        _1["starttls"] &&= case _1["starttls"]
        when "always", "auto" then _1["starttls"].to_sym
        when "false" then false
        else
          :always
        end
      end
    end

    # Return {Hash} representing the URI.
    #
    # `format` should be one of: `nil` or `:action_mailer` (or `:am`).
    #
    # Format `:action_mailer` matches how {https://guides.rubyonrails.org/action_mailer_basics.html#action-mailer-configuration ActionMailer} should be configured and works around some quirks in Mail v2.8.1.
    #
    # **NOTE** keys with nil-values are stripped.
    # @example default format
    #   URI("imaps+login://user%40gmail.com:p%40ss@imap.gmail.com#sender.org").to_h
    #   # =>
    #   # {auth: "login",
    #   #  host: "imap.gmail.com",
    #   #  port: 465,
    #   #  scheme: "imaps+login",
    #   #  starttls: false,
    #   #  tls: true,
    #   #  user: "user@gmail.com",
    #   #  password: "p@ss"}
    # @return [Hash]
    def to_h
      {
        auth:,
        host:,
        idle_timeout:,
        open_timeout:,
        port:,
        scheme:,
        starttls:,
        tls:
      }.tap do
        unless _1[:auth].nil?
          _1[:user] = decoded_user
          _1[:password] = decoded_password
        end
      end.delete_if { |_k, v| v.nil? }
    end

    # Parse `uri` and instantiate instance of URI::imap.
    # @example
    #   URI::imap.parse("imaps+plain://user:pw@foo.org#sender.org")
    #   #=> #<URI::imap imaps+plain://user:pw@foo.org#sender.org>
    # @return [URI::imap] URI::imap instance from `uri`.
    def self.parse(uri)
      new(*URI.split(uri))
    end

    private

    def scheme_auth
      string_absense_in(scheme.split("+").last, %w[imap imaps insecure])
    end

    # string_presence("")   #=> nil
    # string_presence("  ") #=> nil
    # string_presence(" FOO ") #=> " FOO "
    def string_presence(s)
      s.to_s.strip.then { _1 unless _1.empty? }
    end

    # string_absense_in("foo", %w[bar baz]) #=> "foo"
    # string_absense_in("bar", %w[bar baz]) #=> nil
    def string_absense_in(s, array)
      s unless array.include?(s)
    end
  end

  register_scheme "IMAP", IMAP
  register_scheme "IMAPS", IMAP
end

module UriImapExtensions
  def parse(uri)
    # Ensure 'plus schemes' (e.g., `imap+login://`, `imap+oauth://`) are parsed as URI::imap
    # instead of URI::Generic objects.
    return URI::IMAP.parse(uri) if uri.is_a?(String) && uri.start_with?("imap")

    super
  end
end

URI.singleton_class.prepend(UriImapExtensions)
