# Homebrew cask for ODM.
# To publish: create a public GitHub repo named "homebrew-odm" under the niruvai account and put
# this file at Casks/odm.rb. Users then install with:
#   brew install --cask niruvai/odm/odm
cask "odm" do
  version :latest
  sha256 :no_check

  url "https://github.com/niruvai/odm/releases/latest/download/ODM.dmg"
  name "ODM"
  desc "Multi-connection download manager with one-click video downloads"
  homepage "https://github.com/niruvai/odm"

  depends_on macos: ">= :ventura"

  app "ODM.app"

  zap trash: [
    "~/Library/Application Support/ODM",
    "~/Library/Logs/ODM",
    "~/Library/Preferences/app.odm.ODM.plist",
  ]
end
