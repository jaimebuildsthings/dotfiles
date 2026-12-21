# Usage: hf-update
#
# Fetches the latest version of every model file already in $HF_HUB_CACHE.
# Unchanged files are not downloaded again. Old versions are then pruned (hf
# asks first), but only when every model updated and no download is unfinished.
# Files the repo renamed or dropped are skipped, and listed before that question.
function hf-update --description 'update downloaded Hugging Face models'
    if not set -q HF_HUB_CACHE; or not test -d "$HF_HUB_CACHE"
        echo "hf-update: HF_HUB_CACHE is not set to a folder" >&2
        return 1
    end

    set -l failed
    set -l gone
    for dir in $HF_HUB_CACHE/models--*
        set -l repo (path basename $dir | string replace 'models--' '' | string replace -- '--' '/')
        # Every version on disk, so files missed by an update that was cut short count too
        set -l files
        for snapshot in $dir/snapshots/*/
            set -a files (find $snapshot \( -type f -o -type l \) -not -name '.*' | string replace -- $snapshot '')
        end
        set files (printf '%s\n' $files | string match -v '' | sort -u)

        # Without file names, hf would download the whole repo
        if test (count $files) -eq 0
            echo "$repo: no finished files, skipped"
            continue
        end
        echo "$repo"

        # hf fails on a name the repo no longer has, so leave those out
        set -l remote (hf models ls $repo --recursive --quiet)
        if test $status -ne 0
            set -a failed $repo
            continue
        end
        set -l current
        for file in $files
            if contains -- $file $remote
                set -a current $file
            else
                set -a gone "$repo: $file"
            end
        end
        set files $current
        set -q files[1]; or continue

        hf download $repo $files; or set -a failed $repo
    end

    if set -q gone[1]
        echo "hf-update: no longer in the repo, maybe renamed. Pruning can delete your copy," >&2
        echo "so download the replacement first if you still need it:" >&2
        printf '  %s\n' $gone >&2
    end
    if set -q failed[1]
        echo "hf-update: failed, so nothing was pruned: $failed" >&2
        return 1
    end
    set -l partial (find $HF_HUB_CACHE -name '*.downloadInProgress' -o -name '*.incomplete')
    if set -q partial[1]
        echo "hf-update: not pruning, unfinished downloads:" >&2
        printf '  %s\n' $partial >&2
        return 0
    end
    hf cache prune
end
