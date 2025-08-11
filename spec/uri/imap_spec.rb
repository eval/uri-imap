# frozen_string_literal: true

RSpec.describe URI::IMAP do
  it "has a version number" do
    expect(URI::IMAP::VERSION).not_to be nil
  end

  describe "initialimap" do
    context "with Kernel.URI()" do
      specify do
        expect(URI("imap+login://foo")).to be_a(URI::IMAP)
      end
    end

    context "with URI.parse()" do
      specify do
        expect(URI.parse("imap+login://foo")).to be_a(URI::IMAP)
      end
    end
  end

  def parse(uri)
    URI(uri)
  end

  describe "#starttls" do
    shared_examples "starttls of uri" do |uri, expected, meta|
      describe uri.inspect, meta.inspect do
        specify do
          expect(parse(uri).starttls).to eql(expected)
        end
      end
    end

    [
      sample("imap+insecure://foo", false),
      sample("imap://localhost", false),
      sample("imap://127.0.0.1", false),
      sample("imap://foo", :always),

      # query takes precedence
      sample("imap://foo?starttls=false", false),
      sample("imap+insecure://localhost?starttls=true", :always),
      sample("imap+insecure://localhost?starttls=always", :always),
      sample("imap+insecure://localhost?starttls=auto", :auto),

      # imaps then always false
      sample("imaps://foo", false),
      sample("imaps://foo?starttls=true", false)
    ].each do |*args|
      include_examples "starttls of uri", *args
    end
  end

  describe "#auth" do
    shared_examples "auth of uri" do |uri, expected, meta|
      describe uri.inspect, meta.inspect do
        specify do
          expect(parse(uri).auth).to eq(expected)
        end
      end
    end

    [
      # no userinfo
      sample("imap://foo", nil),

      # default
      sample("imap://u:p@foo", "plain"),

      # via scheme
      sample("imap+login://u:p@foo", "login"),

      # none nillifies auth
      sample("imap+none://u:p@foo", nil),

      # query is leading
      sample("imap+none://u:p@foo?auth=login", "login")
    ].each do |*args|
      include_examples "auth of uri", *args
    end
  end

  describe "#port" do
    shared_examples "port of uri" do |uri, expected, meta|
      describe uri.inspect, meta.inspect do
        specify do
          expect(parse(uri).port).to eq(expected)
        end
      end
    end

    [
      # local
      sample("imap://localhost", 143),
      sample("imap://127.0.0.1:1025", 1025),

      # (non-)imaps
      sample("imap://foo", 143),
      sample("imap://foo:123", 123),
      sample("imaps://foo", 993),
      sample("imaps://foo:123", 123)
    ].each do |*args|
      include_examples "port of uri", *args
    end
  end

  describe "#decoded_userinfo" do
    shared_examples "decoded_userinfo of uri" do |uri, format, expected, meta|
      describe uri.inspect, meta.inspect do
        specify do
          expect(parse(uri).decoded_userinfo(format:)).to eql(expected)
        end
      end
    end

    [
      # string
      sample("imap://foo.org", :string, nil),
      sample("imap://token@foo.org", :string, "token:"),
      sample("imap://user:token@foo.org", :string, "user:token"),
      sample("imap://user%40gmail.com:pass%2F@foo.org", :string, "user@gmail.com:pass/"),

      # array
      sample("imap://foo.org", :array, nil),
      sample("imap://token@foo.org", :array, ["token", nil]),
      sample("imap://:token@foo.org", :array, [nil, "token"]),
      sample("imap://user%40gmail.com:pass%2F@foo.org", :array, ["user@gmail.com", "pass/"]),

      # to_h
      sample("imap://foo.org", :hash, nil),
      sample("imap://token@foo.org", :hash, {user: "token"}),
      sample("imap://:token@foo.org", :hash, {password: "token"}),
      sample("imap://user%40gmail.com:pass%2F@foo.org", :hash, {user: "user@gmail.com", password: "pass/"})

    ].each do |*args|
      include_examples "decoded_userinfo of uri", *args
    end
  end

  describe "#to_h" do
    describe "format: default" do
      shared_examples "hash of uri" do |uri, includes, meta|
        describe uri.inspect, meta.inspect do
          specify do
            expect(parse(uri).to_h).to include(includes)
          end

          specify do
            expect(parse(uri).to_h.values).to_not include(nil)
          end
        end
      end

      [
        # decoded userinfo
        sample("imaps://user%40gmail.com:pass%2F@foo", {
          user: "user@gmail.com",
          password: "pass/"
        }),
        sample("imap://foo", {
          port: 143,
          starttls: :always,
          tls: false
        })
      ].each do |*args|
        include_examples "hash of uri", *args
      end

      it "doesn't include userinfo when no auth" do
        expect(parse("imap+none://u:p@foo").to_h).to_not include(:user, :password)
      end
    end
  end
end
