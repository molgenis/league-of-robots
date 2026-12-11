# Repository servers role

## Intro

This role uses `files/patchcord_library/srm.key` key as a default key for the creation of all the cryptographic communication.

## TLDR

**! important !** Downloading, testing and deployment work is done on **primary** server ONLY!

0. Login into primary server and become repo user

    [me@mac ~]$ ssh admin@spring+repo-primary
    [me@repo-primary ~]$ sudo -u repo bash
    [admin@repo-primary ~]$ cd /mnt/repos


1. Download packets into cache and automatically generate version with current timestamp

    [repo@repo-primary /mnt/repos]$ # Option 1: for one specific repository
    [repo@repo-primary /mnt/repos]$ ./1_sync_repo_to_new_version.sh -d alma9 -r baseos &
        - Log file: /mnt/repos/logs/scripts/alma9/baseos/20260804-104418
    ( press enter )
    [repo@repo-primary /mnt/repos]$ tail /mnt/repos/logs/scripts/alma9/baseos/20260804-104418
            ...
        (2297/2298): zsh-5.8-9.el9.x86_64.rpm            32 MB/s | 2.9 MB     00:00    
        (2298/2298): linux-firmware-20260411-155.5.el9_  38 MB/s | 631 MB     00:16    
          New version created:   /mnt/repos/1versions/alma9/baseos/20260804-104418
        done
    ( press CTRL+c )
    [repo@repo-primary /mnt/repos]$ # Option 2: all repositories for entire distribution
    [repo@repo-primary /mnt/repos]$ ./1_sync_repo_to_new_version.sh -d alma9 &

2. Deploy a specific repository version to a stack

    [repo@repo-primary /mnt/repos]$ # Option 1: for a stack's SPECIFIC repository deploy the specific version
    [repo@repo-primary /mnt/repos]$ ./2_new_repo_distribution.sh -s nb -d alma9 -r perun -v 20260804-112904
    [repo@repo-primary /mnt/repos]$ # Option 2: for a stack's ALL repositories deploy the specific version
    [repo@repo-primary /mnt/repos]$ ./2_new_repo_distribution.sh -s nb -d alma9 -r ALL -v 20260804-112904

3. Cleaning up dead links

    [repo@repo-primary /mnt/repos]$ ./3_clean_deploy_dead_links.sh
    [repo@repo-primary /mnt/repos]$ ./4_clean_unused_versions.sh

## Fresh repo-server installation

### Prepare system

The role generates an ed25519 key for `repo` user on the `primary`, then deliberately fails.
The public key must be added to `users.yml` and `regular_users.yml` must be rerun on the
`secondary` system.

### Systemd services

**On both primary and secondary systems:**

 - systemd `repo-download_cache.timer` runs hourly `repo-download_cache.service`
 - service executes `1_sync_repo_to_new_version.sh -0`
 - script `1` downloads latest version of repository into `0cache`

**On primary system only**

 - `repo-sync.timer` runs hourly `repo-sync.service`
 - service rung `5_sync_servers.sh` script which syncronizes the `1versions/` and
   `2deploy/` directories between the systems (the removed versions on primary are
   also deleted on secondary)

### Automatic hourly download

Will fail because of an inital empty 0cache. So in order to prepare system for
production, you must first populate repositories in each distribution - with
_first download_.

So on fresh system, run

    ./1_sync_repo_to_new_version.sh -d alma9

or

    ./1_sync_repo_to_new_version.sh -d [OS distribution name] -r [repository name]

## Hourly cache and server synchronization

There is next-to-impossible to make a good synchronization of two servers that
have large versions changes, without waiting a long time for each `rsync` finish`
(which depends on network speed, disk and memory capacity and usage).

Therefore systems CONSTANTLY download cached rpm's from upstream storage. This ensure two things
 - both servers are updated with the same content
 - version-propagation is almost instantaneous

But since the download script must update existing Distributions and Repositories,
while NOT all repositories that we label as 'mirror-capable' (marked with
`repo_server_download: true` in the `group_vars/all/repos.yml`) should actually donwload
only the ones on the server.

synchronization script:
 - therefore script parses only existing cached Distros and Repositories, then
   syncronizes only those (`./1_sync_repo_to_new_version.sh -0`)
 - with option `-0`

## Dependecies and configuration

This role has dependency on _rsyncd_ role that provides rsync module configuration.
Rsyncd role itself has a dependency on the _sshd_ role.

Variables

 - `global_repo_servers` need exactly one `primary: true` (the role fails otherwise)
 - `repo_manager: 'mirror'` has to be set on client stacks, in oreder to use mirror servers

## Repository settings

The Repository Server role mirrors local repositories based on the `yum_repos` variable in `group_vars/all/repos.yml`.

Deployment Logic
 - Filtering: Only repositories with `repo_server_download: True` are processed.
 - Remote server file structure
   - All repositroy configuration files are stored inside top directory /mnt/repos/dnf/repos.d/
   - Master Config: A `[distribution].conf` file is created at the root of the `repos.d` folder to point to the specific distribution directory.
   - All the Repo Files for specific distrubution are stored inside `/mnt/repos/dnf/repos.d/[distribution]/` (e.g. `.../repos.d/alma9/`).


## Scripts in the /mnt/repos/ folders

Script deployed on both primary and secondary machines

   - `1_xxx.sh` script syncronizes (download) the latest packages and creates
     a new version of this synchronization

Scripts deployed exclusively on the primary server

   - `2_new_repo_distribution.sh` script exposes (either latest or selected) version
     as a deployed version for specific stack
   - `3_clean_deploy_dead_links.sh` removes dead links
   - `4_clean_unused_versions.sh` removes the versions that are not used by any of the stacks
   - `5_sync_servers.sh` syncronizes primary server with the secondary one`

## Server file storage

The total size of the individual repositories varies, but can be easily 100GB or
more. Therefore to save the space of the each version, the packages are downloaded
to the `0cache/[distribution]` directory. And all the future synchronization
update this entire structure **every time** we (or hourly service) syncronizes
upstream repository with cache.

Versions are stored by making copy (on write - reflink) into `1versions` folder at
the end of each synchronization. This enforces that the actually used disk space
is reduced to bare minimum.

If upstream repository removes a package, the same package will also be deleted from 0cache.
If we made at least one version of the cache, which contains this (now deleted)
package, then that version still holds it.

In other words: files (packages) are deleted, when they are gone from both cache
and versions.

## Local repository of custom packages CPEL

 1. copy files to server
    ```
     user@home$ scp .rpm to [admin]@repo-primary:.
    ```
 2. login to server
    ```
     user@home$ ssh [admin]@repo-primary
     admin@repo-primary$ sudo mv *.rpm /mnt/repos
     admin@repo-primary$ sudo chown repo:repo /mnt/repos/*.rpm
    ```
 2. become repo user
    ```
     admin@repo-primary$ sudo -u repo bash
    ```
    set variable `_cpel_dir` and point it to `/mnt/repos/1versions/[distro]/cpel`
    ```
     repo@repo-primary$ _cpel_dir="/mnt/repos/0cache/alma9/cpel"
     repo@repo-primary$ test -d "${_cpel_dir}/Packages" || mkdir -p "${_cpel_dir}/Packages"
     repo@repo-primary$ mv /mnt/repos/*.rpm "${_cpel_dir}/Packages"
     repo@repo-primary$ createrepo_c "${_cpel_dir}/"
    ```
 3. Make version from this repository
    **Note**: local repository does not have upstream source, and therefore it is
    **missing the .repo configuration** file. Therefore you must additionally
    **use `-M` argument for local repositories.**
    ```
     repo@repo-primary$ ./1_sync_repo_to_new_version.sh -d alma9 -r cpel -M
    ```
 4. link stack to cpel
    ```
     repo@repo-primary$ ./2_new_repo_distribution.sh -s [stack_abbrevation] -d alma9 -r cpel
    ```

## Debug

### Getting size and other information for all repositories of specific distribtuion

```
    ssh [admin-usernam]@spring+repo-primary
    sudo -u repo bash
    cd /mnt/repos
    dnf repoinfo --conf /mnt/repos/dnf/repos.d/oracle8.conf
    ...
    Repo-id      : ol8_appstream
    Repo-name    : Oracle Linux 8 Application Stream (x86_64)
    Repo-size    : 312 G
    Available Packages: 10,842
```

## Certificates

Repo servers are currently created in the `patchcord_library`. Therefore the cerfiticates
are stored in the `files/patchcord_library/` folder.

To create and encrypt certificate

```
    openssl req -x509 -newkey rsa:4096 -keyout files/patchcord_library/srm.key -out files/patchcord_library/srm.pem -sha256 -days 3650 -nodes -subj "/C=NL/ST=Groningen/L=Groningen/O=UMCG/OU=GCC/CN="
    ansible-vault encrypt --encrypt-vault-id patchcord_library files/patchcord_library/srm.key
```

## Diagrams

### Sequence diagram

```mermaid
sequenceDiagram
    participant Remote as Remote Repos of Alma, Rocky, Oracle, Lustre, irods ...
    box transparent repo-primary
        participant P0cache as 0cache Local Mirror Full Copy
        participant P1versions as 1versions
        participant P2deploy as 2deploy
    end
    box transparent repo-secondary
        participant S0cache as 0Cache Local Mirror Full Copy
        participant S1versions as 1versions
        participant S2deploy as 2deploy
    end

    loop hourly full dowload (syncronize) remote repositories locally
        Remote ->> P0cache: Download all repositories every hour
        Remote ->> S0cache: Download all repositories every hour
    end
    %%Note right of API: Validate items,<br/>charge payment
    %%par Notify kitchen
    %%    API->>Kitchen: New order ticket
    %%and Confirm to customer
    %%    API-->>App: Order accepted, ETA 30 min
    %%end
    P0cache ->>P1versions: Hardlink latest cache version into versioned repo
    %%API->>Admin: Request pickup

    loop rsync
        P1versions ->> S1versions: each repository version to secondary server
        S1versions -->> S0cache: hardlinked against local 0cache

    end
    P1versions ->> P2deploy: make new deployment for stack
    loop rsync
        P2deploy ->> S2deploy: Syncronize 2deploy to Secondary
    end

```

### Detailed diagram

![Detail diagram](repo_mirror.drawio.png)
