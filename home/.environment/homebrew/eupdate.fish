#!/usr/bin/env fish

source (dirname (status filename))/../functions.fish; or exit

if type --query brew
    # cask の更新を先に実施しておく。auto_updates true の cask の更新も行う。
    if type --query jamf-sudo-autoyes
        eupdate_run jamf-sudo-autoyes brew upgrade --cask --greedy-auto-updates --no-ask
    else
        eupdate_run brew upgrade --cask --greedy-auto-updates --no-ask
    end

    # 依存だけの formula も含めて揃えてから bundle を実行する。
    # bundle 内の個別更新では共有ライブラリの他の利用側が古いまま残り、cargo などが起動できなくなる。
    eupdate_run brew upgrade --formula --no-ask

    eupdate_run brew bundle --global dump --force --no-go
    and eupdate_run brew bundle --global install

    eupdate_run brew doctor
else
    echo 'Skip brew'
end

exit $eupdate_exit_code
