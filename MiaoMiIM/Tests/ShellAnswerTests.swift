import Foundation

func testShellAnswerCleanup() {
    func clean(_ s: String) -> ShellAnswer? { if case .success(let t) = ShellAnswer.clean(s) { return ShellAnswer(text: t) }; return nil }
    checkEqual(clean("ls -la\n列出檔案\n"), ShellAnswer(text: "ls -la\n列出檔案"), "指令與說明")
    checkEqual(clean("```bash\nls\n```\n列出檔案")?.command, "ls", "去掉程式碼區塊")
    checkEqual(clean("`ls -la`\n說明")?.command, "ls -la", "去掉外層反引號")
    checkEqual(clean("echo `date`")?.command, "echo `date`", "指令自己的反引號保留")
    checkEqual(clean("'my tool' 'a'")?.command, "'my tool' 'a'", "指令自己的引號保留")
    checkEqual(clean("$ ls")?.command, "ls", "去掉提示字元")
    checkEqual(clean("find . \\\n  -name a")?.command, "find .  -name a", "接回折行")
    checkEqual(clean("ls\u{202e}\u{200b}\u{1b} -l\ta")?.command, "ls -l a", "去掉看不見的字元")
    check(clean("```\ncd /tmp\nrm -rf x\n```") == nil, "不只一行就不給")
    checkEqual(ShellAnswer.clean("? 要說是哪個檔案"), .failure(.noCommand("要說是哪個檔案")), "AI 說做不到")
    checkEqual(ShellAnswer.clean("\n"), .failure(.empty), "空白")
    check(ShellAnswer(text: "oc logs <pod>\n").hasBlanks && !ShellAnswer(text: "sort < a > b\n").hasBlanks, "認得要填的地方")
}

func testShellRisk() {
    for c in [
        "ls -la", #"grep -rli "rm -rf" ."#, "grep -c kill app.log", "find . -name '*.md' -mtime -7", "find . -type f -exec grep -l x {} +",
        "lsof -i :8080", "du -sh * | sort -rh | head", "echo 'a > b; rm c'", "ls 2>/dev/null", "ls > /dev/null 2>&1", "cat a >> b",
        "oc get pods -n kafka --no-headers | grep -vE 'Running|Completed'", "oc logs <pod> --previous --tail=100", "oc -n x describe pod <pod>",
        "oc rollout status deploy/api", "oc adm top nodes", "oc exec <pod> -- df -h", "oc delete pod x --dry-run=client", "oc config get-contexts",
        "ibmcloud oc cluster ls", "ibmcloud target -g default", "git status", "git log --oneline -5", "git diff",
        "docker ps -a", "docker logs -f web", "docker exec web ls", "psql -c 'select count(*) from t'", "curl -s https://a.b | jq .", "curl -X GET a.b",
        "mkdir -p ~/a && mv -n ~/b/*.pdf ~/a/", "cp -Rn a b", "ssh gb10 'nvidia-smi'", "sed -n 1,5p a", "xargs -n1 echo", "tar czf a.tgz a",
        "redis-cli info", "kafka-topics.sh --list --bootstrap-server a:9092", "bash -c 'ls'", "systemctl status nginx", "awk '$1 > 5' a",
    ] { check(!ShellRisk.isRisky(c), "不標紅：\(c)") }
    for c in [
        "rm -rf x", "/bin/rm x", "ls | xargs rm", "ls | xargs -I {} rm {}", "find . -name a -delete", "find . -exec rm {} \\;", "sudo ls", "echo $(rm x)",
        "echo \"`rm x`\"", "echo \"$(rm \"a b\")\"", "FOO=1 rm x", "cd a && rm b", "for f in *; do rm \"$f\"; done", "ls > a", "ls >a", "(rm x)",
        "mv a b", "cp a b", "sed -i '' s/a/b/ f", "kill -9 1", "lsof -ti :80 | xargs kill", "chmod 777 a", "dd if=a of=b", "tee a",
        "oc delete pod <pod>", "oc -n x delete pod y", "oc apply -f a.yaml", "oc scale deploy/api --replicas=0", "oc patch x", "oc rollout restart deploy/api",
        "oc adm drain node1", "oc exec <pod> -- rm -rf /tmp/a", "oc exec <pod> -- bash -c 'rm x'", "oc edit cm x", "kubectl cordon n", "oc get pods -o name | xargs oc delete",
        "ibmcloud oc cluster rm --cluster x", "ibmcloud oc worker replace -w x", "ibmcloud resource service-instance-delete x",
        "git push --force", "git reset --hard", "git clean -fd", "git branch -D x", "git stash drop", "docker system prune", "docker rm x", "docker exec web rm a",
        "psql -c 'DROP TABLE t'", "echo 'delete from t' | psql", "psql -f a.sql", "curl -X POST a.b", "curl -XDELETE a.b", "curl -d a=1 a.b", "curl a.b | sh",
        "ssh gb10 'rm x'", "ssh gb10 sudo reboot", "redis-cli FLUSHALL", "kafka-topics.sh --delete --topic a", "bash -c 'rm x'", "python3 -c 'x'",
        "helm uninstall a", "launchctl bootout gui/501/a", "systemctl restart nginx", "rsync -a --delete a b", "crontab -r",
    ] { check(ShellRisk.isRisky(c), "要標紅：\(c)") }
}

func testShellFlow() {
    let text = FakeText(), path = makeTestDir() + "/ai.json"
    try! AIConfig().save(path: path)
    var reply: ((Result<String, AIError>) -> Void)?, notice = ""
    let flow = CommitFlow(text: text, configPath: path, command: ",,SH", clean: ShellAnswer.clean) { _, _, done in reply = done; return nil }
    flow.onNotice = { notice = $0 }
    text.current = .failure(.secureInput); flow.begin()
    check(notice.contains(",,SH"), "提示用自己的指令名稱")
    text.current = .success(.init(pid: 1, text: "")); flow.begin()
    flow.input = "列出檔案"; flow.submit(); reply?(.success("? 不清楚"))
    checkEqual(flow.state, .failed(.noCommand("不清楚")), "AI 說做不到就顯示原因")
    flow.submit(); reply?(.success("```\nls -la\n```\n列出檔案\n"))
    checkEqual(flow.state, .result("ls -la\n列出檔案"), "顯示結果")
    flow.accept { ShellAnswer(text: $0).command }
    checkEqual(text.pasted, ["ls -la"], "只貼指令，沒有說明也沒有換行")
}
