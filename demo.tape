Output assets/demo.gif

Set Shell "powershell"
Set FontSize 14
Set Width 1000
Set Height 550
Set Theme "Catppuccin Mocha"
Set Padding 20
Set TypingSpeed 35ms
Set Framerate 15
Set PlaybackSpeed 1.5

Hide
Type "cd $env:TEMP; Remove-Item -Recurse -Force my_app -ErrorAction SilentlyContinue; cls"
Enter
Sleep 1s
Show

Type "rekeens create my_app --preset=full"
Enter
Sleep 5s

Type "cd my_app"
Enter
Sleep 500ms

Type "rekeens g feature products"
Enter
Sleep 3s

Type "rekeens g model products product id:int name:string price:double?"
Enter
Sleep 2.5s

Type "rekeens g repository products product"
Enter
Sleep 2.5s

Type "rekeens g usecase products get_products"
Enter
Sleep 2.5s

Type "rekeens g screen products product_list"
Enter
Sleep 2.5s

Type "rekeens diff-templates"
Enter
Sleep 3s
