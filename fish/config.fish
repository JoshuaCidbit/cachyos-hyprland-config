if status is-interactive
    # Starship custom prompt
    starship init fish | source
    # Direnv + Zoxide
    command -v direnv &> /dev/null && direnv hook fish | source
    command -v zoxide &> /dev/null && zoxide init fish --cmd cd | source
    # Better ls
    alias ls='eza --icons --group-directories-first -1'
    # Abbrs
    abbr lg 'lazygit'
    abbr gd 'git diff'
    abbr ga 'git add .'
    abbr gc 'git commit -am'
    abbr gl 'git log'
    abbr gs 'git status'
    abbr gst 'git stash'
    abbr gsp 'git stash pop'
    abbr gp 'git push'
    abbr gpl 'git pull'
    abbr gsw 'git switch'
    abbr gsm 'git switch main'
    abbr gb 'git branch'
    abbr gbd 'git branch -d'
    abbr gco 'git checkout'
    abbr gsh 'git show'
    abbr l 'ls'
    abbr ll 'ls -l'
    abbr la 'ls -a'
    abbr lla 'ls -la'
    abbr lmstudio 'nohup lm-studio > /dev/null 2>&1 & disown'
    abbr code 'codium'
    abbr ps 'sudo pacman -S'
    abbr pr 'sudo pacman -R'
    abbr i 'yay -S'
    abbr download 'aria2c -x 16 -s 16 -c '
    abbr update 'flatpak update --noninteractive && flatpak uninstall --unused --noninteractive && yay -Syu --noconfirm && yay -Yc --noconfirm'

    # Sunshine: arranque manual del servicio (el autoarranque esta deshabilitado).
    # fish no permite abbr con espacios ("sunshine start"), asi que se usa una
    # funcion que hace lo mismo y deja el binario real para otros subcomandos.
    function sunshine
        switch "$argv[1]"
            case start
                systemctl --user start app-dev.lizardbyte.app.Sunshine.service
            case stop
                systemctl --user stop app-dev.lizardbyte.app.Sunshine.service
            case '*'
                command sunshine $argv
        end
    end

    # Custom colours
    if set -q KITTY_LISTEN_ON
        kitty @ --to $KITTY_LISTEN_ON set-colors --all ~/.cache/wal/colors-kitty.conf 2>/dev/null
    end
    # pywal: emitir secuencias OSC cuando cambie la paleta (una vez por shell).
    # Solo pywal repinta la terminal: si el tema activo es matugen (u otro),
    # sequences queda con colores viejos de pywal y no debe emitirse.
    function __wal_apply_sequences --on-event fish_prompt
        set -l theme (cat "$HOME/.cache/current_theme" 2>/dev/null)
        if test "$theme" != pywal
            return
        end
        set -l seq_file "$HOME/.cache/wal/sequences"
        test -r "$seq_file"; or return
        set -l hash_line (command sha256sum < "$seq_file" 2>/dev/null)
        set -l current_hash (string split ' ' -- "$hash_line")[1]
        test -n "$current_hash"; or return
        if not set -q __wal_sequences_hash
            set -g __wal_sequences_hash ""
        end
        if test "$__wal_sequences_hash" != "$current_hash"
            cat "$seq_file"
            set -g __wal_sequences_hash "$current_hash"
        end
    end
    # For jumping between prompts in foot terminal
    function mark_prompt_start --on-event fish_prompt
        echo -en "\e]133;A\e\\"
    end
end

fish_add_path --append $HOME/.lmstudio/bin

# Added by LM Studio CLI (lms)
set -gx PATH $PATH $HOME/.lmstudio/bin
# End of LM Studio CLI section

# OmniRoute:
set -gx DATA_DIR $HOME/.config/omniroute
