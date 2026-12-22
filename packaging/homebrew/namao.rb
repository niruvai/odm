# Homebrew cask for Namao (formerly ODM).
# To publish: create a public GitHub repo named "homebrew-namao" under the niruvai account and put
# this file at Casks/namao.rb. Users then install with:
#   brew install --cask niruvai/namao/namao
cask "namao" do
  version :latest
  sha256 :no_check

  url "https://github.com/niruvai/namao/releases/latest/download/Namao.dmg"
  name "Namao"
  desc "Multi-connection download manager with one-click video downloads"
  homepage "https://github.com/niruvai/namao"

  depends_on macos: ">= :ventura"

  app "Namao.app"

  zap trash: [
    "~/Library/Application Support/ODM",
    "~/Library/Logs/ODM",
    "~/Library/Preferences/app.odm.ODM.plist",
  ]
end
