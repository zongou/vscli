#!/bin/sh
set -eu

PROGRAM=$(basename "$0")

msg() { printf '%s: %s\n' "${PROGRAM}" "$*" >&2; }
log() { printf '%s\n' "$*" >> "${TMPDIR-/tmp}/a.log"; }

verify_patch="@@ -99,8 +99,7 @@
  * @returns {Promise<ExtensionSignatureVerificationResult>}
  */
 async function verify(vsixFilePath, signatureArchiveFilePath, verbose) {
-    const args = ['verify', '--package', vsixFilePath, '--signaturearchive', signatureArchiveFilePath];
-    return await execCommand(args, verbose, false);
+    return new ExtensionSignatureVerificationResult(ReturnCode[0], true, 0, '');
 }
 
 /**"
 
installation_root=$(realpath cli)
workbench_dir=${installation_root}/out/vs/code/browser/workbench
revert_patch="${workbench_dir}/revert.patch"


patch_for_android() {
  if [ $# -gt 0 ]; then
    case "$1" in
      help | -h | --help)
        # shellcheck disable=SC2059
        printf "\
Patch vscode to work better on Android\n\

${BLD}${UND}Usage:${RST} ${BLD}${PROGRAM} patch${RST} [INSTALLATION_ROOT]\n"
        return 0
        ;;
      *) ;;
    esac
  fi
  if [ -f "${revert_patch}" ]; then
    msg "patch: already patched."
  else
    msg "patch: start patching..."
    
    js="${workbench_dir}/workbench.js"
    html="${workbench_dir}/workbench.html"
    ext_origin=.origin

    msg "patch: backing up origin files"
    for file in "${js}" "${html}"; do
      if [ ! -f "${file}${ext_origin}" ]; then
        cp "${file}" "${file}${ext_origin}"
      fi
    done

    restore_files() {
      msg "Restoring files..."
      for file in "${js}" "${html}"; do
        cp "${file}${ext_origin}" "${file}"
      done
    }

    on_error() {
      printf "Exiting due to failure.\n" >&2
      restore_files
      exit 1
    }

    on_interrupt() {
      trap - EXIT
      printf "\rExit as requested.\n" >&2
      restore_files
      exit 1
    }

    trap on_error EXIT
    trap on_interrupt HUP INT TERM

    # msg "patch: change command panel width to ${commandPanelWidth}"
    # commandPanelWidth=.76
    # ## -	,t=Math.min(this.j.width*.62,Fje.f);
    # sed -E -i "s^(Math.min\\(this\\.\w\\.width\*)(\\.[0-9]+)^\\1${commandPanelWidth}^" "${js}"
    # ## +	,t=Math.min(this.j.width*.80,Fje.f);
    # grep -E -o -q '(Math\.min\(this\.\w\.width\*)(\.[0-9]+)' "${js}"

    msg "patch: fix keyboard popping up when scrolling"
    ## (e.type===Ks.Change||e.type===Ks.Contextmenu)
    EventType=$(grep -Eo "\(e.type===\w+\.Change\|\|\w+\.type===\w+\.Contextmenu\)" "${js}" | grep -Eo '[^ =]+\.Contextmenu' | cut -d'.' -f1)
    test -n "${EventType}"

    var=eventType

    # ;this.inertia(e,b,o,Math.abs(f)/g,f>0?1:-1,p,Math.abs(v)/g,v>0?1:-1,m)}this.dispatchEvent(this.newGestureEvent(On.End,c.initialTarget)),delete this.activeTouches[l.identifier]}this.dispatched&&(t.preventDefault(),t.stopPropagation(),this.dispatched=!1)}
    sed -E -i "s#(;this\.\w+\\(\w,\w,\w,Math.abs\\(.\\)/\w,\w>0\\?1:-1,\w,Math.abs\\(.\\)/\w,\w>0\\?1:-1,\w\\))#\1,this.${var}=${EventType}.Change#g" "${js}"
    sed -E -i "s#(\\[\w\\.\w+\\]\\}this.\w+&&\\()(\w.preventDefault\\(\\),)#\\1this.${var}!==${EventType}.Change\\&\\&\\2this.${var}=void 0,#g" "${js}"
    # ;this.inertia(e,b,o,Math.abs(f)/g,f>0?1:-1,p,Math.abs(v)/g,v>0?1:-1,m),this.eventType=On.Change}this.dispatchEvent(this.newGestureEvent(On.End,c.initialTarget)),delete this.activeTouches[l.identifier]}this.dispatched&&(this.eventType!==On.Change&&t.preventDefault(),this.eventType=void 0,t.stopPropagation(),this.dispatched=!1)}
    grep -E -o -q ";this\.\w+\(\w,\w,\w,Math.abs\(.\)/\w,\w>0\?1:-1,\w,Math.abs\(.\)/\w,\w>0\?1:-1,\w\),this\.${var}=${EventType}\.Change}this\.\w+\(this\.\w+\(${EventType}\.End,\w\.\w+\)\),delete this\.\w+\[\w\.identifier\]}this\.\w+&&\(this\.eventType!==${EventType}\.Change&&t\.preventDefault\(\),this\.eventType=void 0,\w.stopPropagation\(\),this\.\w+=!1\)}" "${js}"

    viewportInteractiveWidget=resizes-content
    msg "patch: add html viewport content interactive-widget=${viewportInteractiveWidget}"
    # <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, minimum-scale=1.0, user-scalable=no">
    sed -E -i "s/(<meta name=\"viewport\" )(content=.+)(>$)/\1content=\"width=device-width, initial-scale=1.0, maximum-scale=1.0, minimum-scale=1.0, user-scalable=no, interactive-widget=${viewportInteractiveWidget}\"\3/" "${html}"
    # <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, minimum-scale=1.0, user-scalable=no, interactive-widget=resizes-content">
    grep -E -o -q "<meta name=\"viewport\" content=\".+, interactive-widget=${viewportInteractiveWidget}\">$" "${html}"

    msg "patch: fix context menu for android"
    isAndroid=$(grep -Eo ",\w+=!!\(\w+&&\w+\.indexOf\(\"Android\"\)>=0\)[,;]" "${js}" | cut -d= -f1 | sed s/,//)
    log "isAndroid=${isAndroid}"
    test -n "${isAndroid}"

    # {if(this.j.canRelayout===!1&&!(Ol&&Lg.pointerEvents)){this.hide();return}
    sed -E -i "s^(if\\(this\\.\w+\\.canRelayout===!1&&!\\(\w+&&\w+\\.pointerEvents\\))(\\))^\1\&\&!${isAndroid}\2^" "${js}"
    # {if(this.j.canRelayout===!1&&!(Ol&&Lg.pointerEvents)&&!npt){this.hide();return}
    grep -E -o -q "\(this\.\w+\.canRelayout===!1&&!\(\w+&&\w+\.pointerEvents\)&&!.{1,3}\)\{this\.hide\(\)" "${js}"

    ## Remain the menu opened by menu button
    # ,()=>{this.$&&!(Ol&&Lg.pointerEvents)&&this.$.blur()})),
    sed -E -i "s^(\\{this\\.menubar&&\\!\\(..&&..\\.pointerEvents\\))(&&this\\.menubar\\.blur\\(\\)\\})^\1\&\&!${isAndroid}\2^" "${js}"
    # ,()=>{this.menubar&&!(Ol&&Lg.pointerEvents)&&!npt&&this.menubar.blur()})),
    grep -E -o -q "\(\)=>\{this\.menubar&&!\(\w+&&\w+\.pointerEvents\)&&!.{1,3}&&this\.menubar\.blur\(\)" "${js}"

    ## Remain context menu position after window resize, together with next step
    # showContextView(e,t,s){let n;t?t===this.c.getContainer(De(t))?n=1:s?n=3:n=2:n=1,this.b.setContainer(t??this.c.activeContainer,n),this.b.show(e);
    # sed -E -i "s/(showContextView\\(\w,\w,\w\\)\\{let \w;)(.+)(,this.b.show\\(\w\\))/\\1${isAndroid}?this.b.setContainer(this.c.activeContainer,1):(\\2)\\3/" "${js}"
    # showContextView(e,t,s){let n;npt?this.b.setContainer(this.c.activeContainer,1):(t?t===this.c.getContainer(De(t))?n=1:s?n=3:n=2:n=1,this.b.setContainer(t??this.c.activeContainer,n)),this.b.show(e);
    # grep -E -o -q 'showContextView\(\w,\w,\w\)\{let \w;.{1,3}\?this\.\w.setContainer\(this\.\w.activeContainer,1\):\(' "${js}"

    msg "patch: change default configuration keyboard.dispatch to 'keyCode' for android"
    ## -	,properties:{"keyboard.dispatch":{scope:1,type:"string",enum:["code","keyCode"],default:"code",
    sed -E -i "s^(,properties:\{\"keyboard\.dispatch\":\{scope:1,type:\"string\",enum:\[\"code\",\"keyCode\"\],default:)(\"code\",)^\1${isAndroid}?\"keyCode\":\2^" "${js}"
    ## +	,properties:{"keyboard.dispatch":{scope:1,type:"string",enum:["code","keyCode"],default:npt?"keyCode":"code",
    grep -E -o -q ",properties:{\"keyboard\.dispatch\":{scope:1,type:\"string\",enum:\[\"code\",\"keyCode\"\],default:\w{1,3}\?\"keyCode\":\"code\"," "${js}"

    # msg "patch: fix actionWidget for android"
    # ## -	;c.classList.add("context-view-pointerBlock"),o.add(K(c,ne.POINTER_MOVE,()=>c.remove())),o.add(K(c,ne.MOUSE_DOWN,()=>c.remove()));
    # ## +	;c.classList.add("context-view-pointerBlock"),o.add(K(c,ne.POINTER_MOVE,()=>c.remove())),o.add(K(c,ne.MOUSE_DOWN,()=>c.remove())),o.add(K(c,"touchstart",()=>c.remove())),o.add(K(c,"touchmove",()=>c.remove()));

    # # ;h.classList.add("context-view-pointerBlock"),a.add(G(h,ie.POINTER_MOVE,()=>h.remove())),a.add(ry(h,()=>h.remove()));
    # sed -E -i 's^(;\w\.classList\.add\("context-view-pointerBlock"\),)(a\.add\(\w\(\w,\w{1,2}\.POINTER_MOVE)(,\(\)=>\w\.remove\(\)\)\),\w\.add\(\w{1,2}\(\w,\(\)=>\w\.remove\(\)\)\))(;)^\1\2\3\1"touchstart"\3\1"touchmove"\3\4^g' "${js}"
    # # ;h.classList.add("context-view-pointerBlock"),a.add(G(h,ie.POINTER_MOVE,()=>h.remove())),a.add(ry(h,()=>h.remove()));h.classList.add("context-view-pointerBlock"),"touchstart",()=>h.remove())),a.add(ry(h,()=>h.remove()));h.classList.add("context-view-pointerBlock"),"touchmove",()=>h.remove())),a.add(ry(h,()=>h.remove
    # grep -oE ';h\.classList\.add\("context-view-pointerBlock"\),a.add\(G\(h,ie\.POINTER_MOVE,\(\)=>h\.remove\(\)\)\),a\.add\(ry\(h,\(\)=>h\.remove\(\)\)\);.{200}' "${js}"

    # ,this.B(this.a.onDidLayoutChange(()=>this.r.hide()))}
    # sed -E -i "s^(,)(this\\.\w\\(this\\.a\\.onDidLayoutChange\\(\\(\\)=>this\\.\w\\.hide\\(\\)\\)\\)\\})^\1${isAndroid}||\2^g" "${js}"
    # ,npt||this.B(this.a.onDidLayoutChange(()=>this.r.hide()))}
    # grep -E -o -q ',.{1,3}\|\|this\.\w\(this\.a\.onDidLayoutChange\(\(\)=>this\.\w\.hide\(\)\)\)\}' "${js}"

    ## keyboard does not show in insiders
    ## "editor.experimentalEditContextEnabled": false
    ## https://github.com/microsoft/vscode/commit/3ff1dceedf606ee5cc60ffab6c1132b91ce67228

    msg "patch: fix vsce-sign of extension installing"
    echo "${verify_patch}" | patch -su "${installation_root}/node_modules/@vscode/vsce-sign/src/main.js"

    msg "patch: creating revert patch"
    (
      cd "${workbench_dir}"
      diff -u "workbench.js${ext_origin}" "workbench.js" > "${revert_patch}" || test -f "${revert_patch}"
      diff -u "workbench.html${ext_origin}" "workbench.html" >> "${revert_patch}" || test -f "${revert_patch}"
    )

    msg "patch: removing backup"
    rm "${js}${ext_origin}" "${html}${ext_origin}"

    ## Reset trap for HUP/INT/TERM.
    trap - EXIT
    msg "patch: done patching in ${installation_root}"
  fi
}

revert_patch() {
  if [ $# -gt 0 ]; then
    case "$1" in
      help | -h | --help)
        # shellcheck disable=SC2059
        printf "\
Revert patch\n\

${BLD}${UND}Usage:${RST} ${BLD}${PROGRAM} patch${RST} [INSTALLATION_ROOT]\n"
        return 0
        ;;
      *) ;;
    esac
  fi
  if [ -f "${revert_patch}" ]; then
    (
      cd "${installation_root}/out/vs/code/browser/workbench"
      patch -sup0 -R < "${revert_patch}"
      echo "${verify_patch}" | patch -suR "${installation_root}/node_modules/@vscode/vsce-sign/src/main.js"
      rm "${revert_patch}"
      msg "revert: done reverting."
    )
  else
    msg "revert: nothing to revert"
  fi
}

main() {
  if [ $# -gt 0 ]; then
    case "$1" in
      help | -h | --help)
        printf "\n${BLD}${UND}CUSTOM COMMANDS:${RST}\n\
      ${BLD}patch${RST}                          Patch vscode to work better on Android\n\
      ${BLD}revert${RST}                         Revert patch\n"
        ;;
      patch)
        shift
        patch_for_android "$@"
        ;;
      revert)
        shift
        revert_patch "$@"
        ;;
      *)
        code_cli "$@"
        ;;
    esac
  else
    echo patch or revert
  fi
}

main "$@"
