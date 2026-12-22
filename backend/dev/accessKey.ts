/**
 * Local dev and test only: a fixed RS256 key standing in for Cloudflare Access.
 * `alchemy dev` binds the public half to the Worker (ACCESS_DEV_JWKS) and the tests sign
 * `Cf-Access-Jwt-Assertion` JWTs with the private half. Deploys never bind it, so the
 * deployed Worker only trusts the team keys at /cdn-cgi/access/certs.
 */
export const devAccess = {
  teamDomain: "https://nook-dev.cloudflareaccess.invalid",
  aud: "nook-dev-aud",
  ownerEmail: "accounts@arshath.me",
  serviceClientId: "nook-dev-client.access",
  publicJwk: {"kty":"RSA","n":"u2EBEkS2s2RXewmV7-t4kM5R-gizHtuJ26CwZbVod1nd8wF4fwgnR8-7Dc06k6n1VibnBSDCM5UN2UrinUeeowXYSt9R7zcOE3E9cZdHMD7riInxp5JM-Kyb0V1-JlGwIr0vi_RTAjoCT8U0TrwaqhyOkQd-SGVP5YR-y8tuqPGZr-9kgrgagY4Wv_EkH9nOg82F66qvOzd-pki6dMX00-w2j5L3VCmJXwTmjd1ybuHMgnpNkL1_SI0Fhh_u3t8F6C3_9Wf4aKx9KexY0-moZNbizAob-HCxhY9xJEiOIcsqaY0BOFMMz-S32HSEW2DtC3EyowOll9jpAaZm50mnQw","e":"AQAB","kid":"nook-dev","alg":"RS256","use":"sig"},
  privateJwk: {"kty":"RSA","n":"u2EBEkS2s2RXewmV7-t4kM5R-gizHtuJ26CwZbVod1nd8wF4fwgnR8-7Dc06k6n1VibnBSDCM5UN2UrinUeeowXYSt9R7zcOE3E9cZdHMD7riInxp5JM-Kyb0V1-JlGwIr0vi_RTAjoCT8U0TrwaqhyOkQd-SGVP5YR-y8tuqPGZr-9kgrgagY4Wv_EkH9nOg82F66qvOzd-pki6dMX00-w2j5L3VCmJXwTmjd1ybuHMgnpNkL1_SI0Fhh_u3t8F6C3_9Wf4aKx9KexY0-moZNbizAob-HCxhY9xJEiOIcsqaY0BOFMMz-S32HSEW2DtC3EyowOll9jpAaZm50mnQw","e":"AQAB","d":"JRAb6SQkSzmGwDR2Lt2RnHri5iUAYRMlooaXPZbzUeA5sY5R6jaPpnmlUyaL9pdAisjpGy-OmitacOeKCXgYHcDTNoQTrdBi_V-Bus0kbJuVdQ1r-ixLA0kJDRGEGUpBH63yEKnEHYWh3WtxXD2CvLEnVfJ4fRNlCU360o6rlcjVK7wPW6ECjND-jsrFG8mY7WB0jep3dIkPLdZVy5If2F5kc7Z5L4grwxIrn7Zmt9yT5Rsbuce_K1ssG7e2VMiM77AsEX82ldF2Z4NilZdKsx3BdYDolK7HcFt3lywzIqewbcSZhlbYlDeaSIrpXT28plNBP4krM4dmVXdTFi5lCQ","p":"7EnYuRPYhA4AZzxbI4iY0h1_2S3cCj6CQnuweWOs2RnQ2Is6PC6DrBBlhXq0BSQiLuPDxjt-bUHKQDp6_gd4jFhFSMMoXMsQSRMgPJ6HRNJfFbHFKDbbuT_ygZfx6PxKYphboGOrZYbT48F3_iENMwgtIOrafSPdekwQuceoX-U","q":"ywKmdO7vbCdLL1mxYC6w9zTOW4IqkQV3VD3rG0APx18PwjgHqldJ48yyzEq2wi-HebkyGTKeLiVxegQtj19pIG6wnWlIMmUb1W9VhLfYcJkdPi1wGdvwZy1I4xgQNz-2eZ-uy5ek-CJ0LGHtnbSv1fm1obCwBpwtosnusRAyaAc","dp":"5s37dE1-YP-MRUsfe0YigJtwFqRFG3yToH1RlEFYxXgCGINnDwIgfCJICGojDiKNgV_aC_hxNifdd3-oRBroFa7jfn-jHYD9F2QnSQ9Q8ljLqFVNUErFtd5Q82WIVxyZTFWmqrSw5yscLoz8uK9wRTjnXBAL-9Dctmk2rUHppkE","dq":"p2ZbDkdMZDmOlM_4JKC7ykzf8LNIGGeSe4PHT6QmnrczjmqXX4403sQXl7_wLfX1V5kvx3lm2BSGGyBA1V3OmTDNMC_1maCoL_prYVIcBtUrOO9M5fXnqZy84o4gKP6_oFDdWQKFxRrcAxEJWCb7a41Kibbhn8G_G-I5kgYSGpc","qi":"qbTehXQ8vcAU8IsJe3TbhX1Zc2udTcLcyVZqi_skvU3uVFxAh4aX0dYqMsNkiM2WxH9MH8V-UNyc1s55gpQ8NGVDc6vkOWwal6iH0P7FS-9HitD9ZbGPAqb0asgh4pp3cdMHYKxuFx3ZffDPu_F3GVgf70kUgITvCOPHp6mksWA","kid":"nook-dev","alg":"RS256"}
} as const
