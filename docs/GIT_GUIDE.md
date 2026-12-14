# Git 学习与开发规范
git clone https://github.com/stupid006/life_manager.git
git status / git diff：检查修改。
git switch -c feature/calendar：创建功能分支。
git add <file>；git commit -m "feat: add calendar"；git push -u origin feature/calendar。
在 GitHub 创建 PR，检查差异和 CI，通过后合并；git switch main；git pull --ff-only。
git revert <sha>：以新提交撤销历史修改。避免 reset --hard 和强制推送。
公开仓库不提交个人记录、密钥、公司资料。暂不选择许可证，等待维护者决定。
