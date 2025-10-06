{-# LANGUAGE BlockArguments    #-}
{-# LANGUAGE MultilineStrings  #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE RecordWildCards   #-}

module Main where

import Control.Exception          qualified as Exc
import Control.Monad              qualified as Monad
import Data.Aeson                 qualified as Aeson
import Data.Aeson.Key             qualified as Aeson
import Data.ByteString.Lazy.Char8 qualified as LBS
import Data.CaseInsensitive       qualified as CI
import Data.Maybe                 qualified as Maybe
import Data.Text                  qualified as Text
import Data.Text.Encoding         qualified as Text
import Network.HTTP.Simple        qualified as Http
import Network.HTTP.Types.Status  qualified as Http
import Options.Applicative        qualified as Opt
import System.Console.ANSI        qualified as Ansi
import Text.Printf                qualified as Printf

import Data.Aeson    ((.=))
import Data.Function ((&))


url :: String
url = "https://aur.archlinux.org"

-- | Prints a message in a specific color and then resets.
printColored :: Ansi.Color -> String -> IO ()
printColored color msg = do
    Ansi.setSGR [Ansi.SetColor Ansi.Foreground Ansi.Vivid color]
    putStrLn msg
    Ansi.setSGR [Ansi.Reset]


-- Data type to hold command-line options
data Options = Options
    { verbose :: Bool
    , json    :: Bool
    }


-- | Canonical data type to hold the result, unifying AurStatus and AurStatusVerbose.
-- Fields for verbose/error output are optional (Maybe).
data CheckResult = CheckResult
    { resultStatus    :: Text.Text                  -- ^ "up", "down", or "error"
    , resultCode      :: Int                        -- ^ HTTP code or 0 for network error
    , resultErrorMsg  :: Maybe Text.Text            -- ^ Network error message
    , responseStatus  :: Maybe Http.Status          -- ^ Full HTTP status for verbose
    , responseHeaders :: Maybe Http.ResponseHeaders -- ^ Full headers for verbose
    }


mkCheckError :: Maybe Text.Text -> CheckResult
mkCheckError msg = CheckResult
    { resultStatus    = "error"
    , resultCode      = 0 -- 0 is the designated code for network errors
    , resultErrorMsg  = msg
    , responseStatus  = Nothing
    , responseHeaders = Nothing
    }


mkCheckResult :: Text.Text -> Int -> Http.Response a -> CheckResult
mkCheckResult st cd resp = CheckResult
    { resultStatus    = st
    , resultCode      = cd
    , resultErrorMsg  = Nothing
    , responseStatus  = Just $ Http.getResponseStatus resp
    , responseHeaders = Just $ Http.getResponseHeaders resp
    }


-- | Pure function to convert HTTP Headers (ByteString-based) into an Aeson Object
-- with Text keys and values, ensuring correct encoding.
httpHeadersToObject :: Http.ResponseHeaders -> Aeson.Value
httpHeadersToObject headers =
    Aeson.object $ map headerToPair headers
  where
    headerToPair (hName, hValue) =
        let key = Aeson.fromText (Text.decodeUtf8 (CI.original hName))
            -- ^ HeaderName is ByteString (CI ByteString in http-types), convert to Text Key
            val = Aeson.String (Text.decodeUtf8 hValue)
            -- ^ HeaderValue is ByteString, convert to Text String
         in key .= val


-- | Pure function to convert the CheckResult into the required Aeson Value,
-- conditionally including verbose fields based on Options.
resultToJson :: Options -> CheckResult -> Aeson.Value
resultToJson opts CheckResult{..}
    | verbose opts = Aeson.object $ baseFields ++ verboseFields
    | otherwise    = Aeson.object   baseFields
  where
    baseFields =
        [ "status"    Aeson..= resultStatus
        , "http_code" Aeson..= resultCode
        ]

    verboseFields = concat
        [ responseStatus  & maybe [] \s   ->
            ["response_status"  Aeson..= (Text.pack . show $ s)]
        , resultErrorMsg  & maybe [] \msg ->
            ["error_message"    Aeson..= msg]
        , responseHeaders & maybe [] \hs  ->
            ["response_headers" Aeson..= httpHeadersToObject hs]
        ]


-- Parser for command-line options
optionsParser :: Opt.Parser Options
optionsParser = Options
    <$> Opt.switch
        (  Opt.long "verbose"
        <> Opt.short 'v'
        <> Opt.help "Enable verbose output" )
    <*> Opt.switch
        (  Opt.long "json"
        <> Opt.short 'j'
        <> Opt.help "Enable JSON output" )


-- | Phase 1: Executes the HTTP request and returns a pure CheckResult.
fetchAurStatus :: IO CheckResult
fetchAurStatus = do
    initReq   <- Http.parseRequest $ "HEAD " ++ url
    eResponse <- Exc.try @Exc.SomeException (Http.httpNoBody initReq)
    case eResponse of
        Left ex        -> pure . mkCheckError . Just . Text.pack . show $ ex
        Right response -> do
            let code       = Http.statusCode $ Http.getResponseStatus response
                statusText = if code >= 200 && code < 400 then "up" else "down"
            pure $ mkCheckResult statusText code response


-- | Phase 2: Handles the final output (CLI or JSON).
outputResult :: Options -> CheckResult -> IO ()
outputResult opts res@CheckResult{..} =
    if json opts
    then LBS.putStrLn . Aeson.encode $ resultToJson opts res
    else case resultStatus of
        "error" -> do
            printColored Ansi.Red $
                "Failed to connect to AUR (Network error): "
                ++ Text.unpack (Maybe.fromMaybe "(no error message)" resultErrorMsg)
            printColored Ansi.Red "AUR is down or unreachable."
        "up" -> do
            verboseHeader opts res
            printColored Ansi.Green $ Printf.printf
                "AUR is up and running (HTTP status: %d)."
                resultCode
        "down" -> do
            verboseHeader opts res
            printColored Ansi.Red $ Printf.printf
                "AUR is down or unreachable (HTTP status: %d)."
                resultCode
        _ ->
            printColored Ansi.Yellow "Unknown status computed."


verboseHeader :: Options -> CheckResult -> IO ()
verboseHeader opts CheckResult{..} =
    Monad.when (verbose opts) $ do
        print responseStatus
        print responseHeaders
        putStrLn "-------"


-- | Main execution logic.
checkAurStatus :: Options -> IO ()
checkAurStatus opts = do
    Monad.when (verbose opts && not (json opts)) $ do
        Printf.printf """
            Verbose mode enabled.
            Checking status of: %s
            -------

            """ url
    result <- fetchAurStatus
    outputResult opts result


main :: IO ()
main = do
    let cli =  Opt.fullDesc
            <> Opt.progDesc "Check if the Arch User Repository (AUR) is online."
            <> Opt.header   "cekaur - a simple AUR status checker"
    opts <- Opt.execParser $
            Opt.info (optionsParser Opt.<**> Opt.helper) cli
    checkAurStatus opts
