{-# LANGUAGE OverloadedStrings #-}

import Network.HTTP.Simple
import Options.Applicative

import Control.Exception         (try, SomeException)
import Control.Monad             (when)
import Data.Aeson                (ToJSON, toJSON, object, (.=), encode)
import Data.Text                 (Text)
import Network.HTTP.Types.Status (statusCode)

import Data.ByteString.Lazy.Char8 qualified as LBS

-- Data type to hold command-line options
data Options = Options
    { verbose :: Bool
    , json    :: Bool
    }

-- Data type for JSON output
data AurStatus = AurStatus
    { status    :: Text
    , httpCode  :: Int
    }

-- Aeson instance for AurStatus
instance ToJSON AurStatus where
    toJSON (AurStatus st code) =
        object ["status" .= st, "http_code" .= code]

-- Parser for command-line options
optionsParser :: Parser Options
optionsParser = Options <$> verbP <*> jsonP
  where
    verbP = switch
        $  long  "verbose"
        <> short 'v'
        <> help  "Enable verbose output"
    jsonP = switch
        $  long  "json"
        <> short 'j'
        <> help  "Enable JSON output"

-- Function to perform the check
checkAurStatus :: Options -> IO ()
checkAurStatus opts = do
    let url = "https://aur.archlinux.org"

    -- In verbose mode, print initial information
    when (verbose opts && not (json opts)) $ do
        putStrLn "Verbose mode enabled."
        putStrLn $ "Checking status of: " ++ url
        putStrLn "---"

    -- Create a HEAD request
    initReq <- parseRequest $ "HEAD " ++ url

    -- Execute the request and handle potential network errors
    eResponse <- try @SomeException (httpNoBody initReq)

    case eResponse of
        Left ex -> do
            -- Handle network or other exceptions
            let
                statusText = "error"
                code       = 0
                errorMsg   = "Failed to connect to AUR: " ++ show ex
            if json opts
                then LBS.putStrLn $ encode (AurStatus statusText code)
                else do
                    putStrLn errorMsg
                    putStrLn "\nAUR is down or unreachable (Network error)."

        Right response -> do
            -- Handle successful request
            let
                code = statusCode $ getResponseStatus response
                statusText =
                    if code >= 200 && code < 400
                        then "up"
                        else "down"
            if json opts
                then LBS.putStrLn $ encode (AurStatus statusText code)
                else do
                    -- Verbose output for non-JSON
                    when (verbose opts) $ do
                        print $ getResponseStatus  response
                        print $ getResponseHeaders response
                        putStrLn "---"
                    -- Standard text output
                    if statusText == "up" then
                        putStrLn $
                            "AUR is up and running (HTTP status: " ++ show code ++ ")."
                    else
                        putStrLn $
                            "AUR is down or unreachable (HTTP status: " ++ show code ++ ")."

main :: IO ()
main = do
    let cli =  fullDesc
            <> progDesc "Check if the Arch User Repository (AUR) is online."
            <> header "cekaur - a simple AUR status checker"
    opts <- execParser $ info (optionsParser <**> helper) cli
    checkAurStatus opts
