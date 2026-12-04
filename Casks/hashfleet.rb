cask "hashfleet" do
  version "1.0.2"
  sha256 "dccbadfe3c8dccb2e2729d9d51b937a0799a589c44744eaddeeb073f9f724570"

  url "https://github.com/SMWARREN/HashFleet/releases/download/v#{version}/HashFleet-#{version}-macos-arm64.zip"
  name "Hash Fleet"
  desc "Native mining fleet monitoring app"
  homepage "https://hashfleet.app"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Hash Fleet.app"
end
