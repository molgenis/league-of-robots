############################################################################################
# Mapping ciphers/algorithms to cipher suites / families is a mess.                        #
# For available mappings see Python code in repo at                                        #
#     https://gitlab.com/redhat-crypto/fedora-crypto-policies/tree/master\                 #
#     /python/policygenerators/*.py                                                        #
# or on the machine at                                                                     #
#     /usr/share/crypto-policies/python/policygenerators/*.py s.                           #
# E.g. one of the mappins is:                                                              #
#    ECDHE-SECP256R1-SHA2-256': 'ecdh-sha2-nistp256',                                      #
# where                                                                                    #
#    ECDHE-SECP256R1-SHA2-256 = value used by the system wide "crypto_policies",           #
#                               which is in the format key_exchange-group-hash:            #
#        ECDHE     = value for key_exchange@SSH in this config file.                       #
#        SECP256R1 = value for group@SSH in this config file.                              #
#        SHA2-256  = value for hash@SSH in this config file.                               #
#    ecdh-sha2-nistp256 = corresponding value for "KexAlgorithms" in OpenSSH config files. #
# See the policy files in                                                                  #
#     /usr/share/crypto-policies/policies/*.pol                                            #
# for possible values for key_exchange@SSH, group@SSH, hash@SSH, etc.                      #
# All subpolicy files must have a name consisting of subpolicy in UPPERCASE                #
# and extension in lowercase: SUBPOLICY.pmod                                               #
############################################################################################

#
# Require at least 4096 bits for all RSA ciphers.
#
min_rsa_size@SSH = 4096
#
# CBC ciphers in SSH are considered vulnerable to plaintext recovery attacks
# and disabled by default in client OpenSSH 7.6 (2017) and server OpenSSH 6.7 (2014).
#
cipher@SSH = -*-CBC
#
# For Key EXchange (KEX):
#  * Disable NIST ecdh-sha2-nistp* algorithms (SECP* groups)
#  * Disable diffie-hellman-group algorithms with < 4096 bits (FFDHE groups < 4096)
#  * Enable sntrup761x25519-sha512 and sntrup761x25519-sha512@openssh.com
#    The post-quantum sntrup761 algorithm is already available in the OpenSSH suite
#    and provides better security against attacks from quantum computers.
#     * Add SNTRUP for "key_exchange"
#     * X25519 is already present in the DEFAULT policy for "group"
#     * SHA2-512 is already present in the DEFAULT policy for "hash"
#  * Enable mlkem768x25519-sha256
#    The post-quantum mlkem768 algorithm is already available in the OpenSSH suite
#    and provides better security against attacks from quantum computers.
#     * Add KEM-ECDH for "key_exchange"
#     * Add MLKEM768-X25519 for "group"
#     * SHA2-256 is already present in the DEFAULT policy for "hash"
#
key_exchange@SSH = +KEM-ECDH +SNTRUP
group@SSH = -SECP256R1 -SECP521R1 -SECP384R1 -FFDHE-2048 -FFDHE-3072 +MLKEM768-X25519
mac@SSH = -HMAC-SHA1*
sign@SSH = -ECDSA-*